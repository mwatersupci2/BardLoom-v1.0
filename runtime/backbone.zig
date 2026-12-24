// CPU inference mathematical kernel for the actual pre-norm Bard GQA architecture.
// Keep weights as mapped FP16; accumulation, norms, softmax and RoPE use FP32.
// One token at a time, caller-managed KV cache. No learned parameters fabricated.
// Reference: bard_gqa64.py, bard_rope.py. Exact trained pointer parameters are
// preserved but deliberately bypassed by current hybrid PROSE/GAME path.
const std=@import("std");
pub const Config=extern struct{vocab:u32,context:u32,width:u32,layers:u32,query_heads:u32,kv_heads:u32,theta:f32};
pub const Span=extern struct{offset:u64,values:u64}; // offset in f16 elements
pub fn dot(a:[]const f32,b:[]const f16) f32 {
    var s:@Vector(8,f32)=@splat(0);
    var i:usize=0;
    while(i+8<=a.len):(i+=8){
        const x:@Vector(8,f32)=a[i..][0..8].*;
        const y:@Vector(8,f16)=b[i..][0..8].*;
        s+=x*@as(@Vector(8,f32),@floatCast(y));
    }
    var r=@reduce(.Add,s);
    while(i<a.len):(i+=1)r+=a[i]*@as(f32,@floatCast(b[i]));
    return r;
}
pub fn dot32(a:[]const f32,b:[]const f32) f32 {
    var r:f32=0; for(a,b)|x,y|r+=x*y;return r;
}
pub fn linear(x:[]const f32,w:[]const f16,y:[]f32) void {
    for(y,0..)|*o,i|o.*=dot(x,w[i*x.len..][0..x.len]);
}
pub fn norm(x:[]const f32,w:[]const f16,b:[]const f16,y:[]f32) void {
    var m:f64=0;for(x)|v|m+=v;m/=@as(f64,@floatFromInt(x.len));
    var ss:f64=0;for(x)|v|{const t=@as(f64,v)-m;ss+=t*t;}
    const iv:f32=@floatCast(1.0/@sqrt(ss/@as(f64,@floatFromInt(x.len))+1e-5));
    for(x,w,b,y)|v,s,t,*z|z.*=(v-@as(f32,@floatCast(m)))*iv*@as(f32,@floatCast(s))+@as(f32,@floatCast(t));
}
pub fn softmax(x:[]f32) void {
    var mx:f32=-std.math.inf(f32);for(x)|v|mx=@max(mx,v);
    var sum:f32=0;for(x)|*v|{v.*=@exp(v.*-mx);sum+=v.*;}
    for(x)|*v|v.*/=sum;
}
// A&S 7.1.26 erf approximation, max absolute erf error about 1.5e-7.
// This is not a learned or stylistic operation. Compare with PyTorch GELU.
pub fn gelu(x:f32) f32 {
    const z=@abs(x)*0.7071067811865475;
    const t:f32=1/(1+0.3275911*z);
    const erf:f32=1-(((((1.061405429*t-1.453152027)*t)+1.421413741)*t-0.284496736)*t+0.254829592)*t*@exp(-z*z);
    return 0.5*x*(1+if(x<0)-erf else erf);
}
pub fn rope(x:[]f32,head:usize,heads:usize,pos:usize,theta:f32) void {
    for(0..heads)|h|for(0..head/2)|j|{
        const p=@as(f32,@floatFromInt(pos))*std.math.pow(f32,theta,-2*@as(f32,@floatFromInt(j))/@as(f32,@floatFromInt(head)));
        const c=@cos(p);const s=@sin(p);const a=x[h*head+j];const b=x[h*head+j+head/2];
        x[h*head+j]=a*c-b*s;x[h*head+j+head/2]=b*c+a*s;
    };
}
fn tensor(w:[]const f16,sp:Span,n:usize)![]const f16{
    if(sp.values!=n or sp.offset>w.len or sp.values>w.len-sp.offset)return error.TensorShape;
    return w[@intCast(sp.offset)..][0..n];
}
pub fn validate(cfg:Config,weights:[]const f16,spans:[]const Span)!void{
    const d:usize=cfg.width;const L:usize=cfg.layers;const v:usize=cfg.vocab;
    if(d==0 or L==0 or v==0 or cfg.context==0 or cfg.query_heads==0 or cfg.kv_heads==0 or d%cfg.query_heads!=0 or cfg.query_heads%cfg.kv_heads!=0 or (d/cfg.query_heads)%2!=0 or cfg.theta<=0 or d>4096 or L>256 or v>262144)return error.BadConfig;
    if(spans.len!=1+9*L+2)return error.TensorTable;
    const kv:usize=cfg.kv_heads*(d/cfg.query_heads);
    _=try tensor(weights,spans[0],v*d);
    for(0..L)|i|{
        const sizes=[_]usize{d,d,d,d,d*d,2*kv*d,d*d,4*d*d,4*d*d};
        for(sizes,0..)|n,j|_=try tensor(weights,spans[1+9*i+j],n);
    }
    _=try tensor(weights,spans[1+9*L],d);
    _=try tensor(weights,spans[2+9*L],d);
}
pub fn forward(a:std.mem.Allocator,cfg:Config,weights:[]const f16,spans:[]const Span,token:u32,pos:usize,capacity:usize,kcache:[]f16,vcache:[]f16,hidden:[]f32,logits:[]f32,pre_norm_out:?[]f32)!void {
    try validate(cfg,weights,spans);
    if(token>=cfg.vocab or capacity>cfg.context or pos>=capacity)return error.BadPosition;
    const d:usize=cfg.width;const L:usize=cfg.layers;const v:usize=cfg.vocab;const head=d/cfg.query_heads;const kv=cfg.kv_heads*head;
    const need=L*capacity*kv;
    if(kcache.len!=need or vcache.len!=need or hidden.len!=d or logits.len!=v)return error.BadBuffer;
    if(pre_norm_out) |out|if(out.len!=d)return error.BadBuffer;
    const x=try a.alloc(f32,d);const h=try a.alloc(f32,d);const q=try a.alloc(f32,d);
    const keyval=try a.alloc(f32,2*kv);const att=try a.alloc(f32,d);
    const z=try a.alloc(f32,d);const ff=try a.alloc(f32,4*d);const scores=try a.alloc(f32,pos+1);
    const embed=try tensor(weights,spans[0],v*d);
    for(x,embed[@as(usize,token)*d..][0..d])|*y,e|y.*=@floatCast(e);
    for(0..L)|i|{
        const s=spans[1+9*i..][0..9];
        norm(x,try tensor(weights,s[0],d),try tensor(weights,s[1],d),h);
        linear(h,try tensor(weights,s[4],d*d),q);
        linear(h,try tensor(weights,s[5],2*kv*d),keyval);
        rope(q,head,cfg.query_heads,pos,cfg.theta);rope(keyval[0..kv],head,cfg.kv_heads,pos,cfg.theta);
        const c=i*capacity*kv;
        for(0..kv)|j|{kcache[c+pos*kv+j]=@floatCast(keyval[j]);vcache[c+pos*kv+j]=@floatCast(keyval[kv+j]);}
        @memset(att,0);
        for(0..cfg.query_heads)|j|{
            const ki=j/(cfg.query_heads/cfg.kv_heads);
            const query=q[j*head..][0..head];const dst=att[j*head..][0..head];
            for(scores,0..)|*score,t|score.*=dot(query,kcache[c+t*kv+ki*head..][0..head])/@sqrt(@as(f32,@floatFromInt(head)));
            softmax(scores);
            for(scores,0..)|s0,t|for(dst,vcache[c+t*kv+ki*head..][0..head])|*o,val|{o.*+=s0*@as(f32,@floatCast(val));};
        }
        linear(att,try tensor(weights,s[6],d*d),z);for(x,z)|*o,f|o.*+=f;
        norm(x,try tensor(weights,s[2],d),try tensor(weights,s[3],d),h);
        linear(h,try tensor(weights,s[7],4*d*d),ff);for(ff)|*f|f.*=gelu(f.*);
        linear(ff,try tensor(weights,s[8],4*d*d),z);for(x,z)|*o,f|o.*+=f;
    }
    if(pre_norm_out)|out|@memcpy(out,x);
    norm(x,try tensor(weights,spans[1+9*L],d),try tensor(weights,spans[2+9*L],d),hidden);
    linear(hidden,embed,logits);
}
pub export fn bard_backbone_step(cfg:*const Config,weights:[*]const f16,weight_values:usize,spans:[*]const Span,span_count:usize,token:u32,pos:usize,capacity:usize,kcache:[*]f16,vcache:[*]f16,cache_values:usize,hidden:[*]f32,logits:[*]f32,pre_norm:[*]f32) callconv(.c) i32{
    var arena=std.heap.ArenaAllocator.init(std.heap.page_allocator);defer arena.deinit();
    forward(arena.allocator(),cfg.*,weights[0..weight_values],spans[0..span_count],token,pos,capacity,kcache[0..cache_values],vcache[0..cache_values],hidden[0..cfg.width],logits[0..cfg.vocab],pre_norm[0..cfg.width]) catch return -1;
    return 0;
}
test "deterministic tiny zero-residual backbone and cache boundary" {
    const cfg=Config{.vocab=2,.context=2,.width=2,.layers=1,.query_heads=1,.kv_heads=1,.theta=10000};
    const sizes=[_]usize{4,2,2,2,2,4,8,4,16,16,2,2};
    var w:[64]f16=@splat(0);var spans:[12]Span=undefined;var off:usize=0;
    for(sizes,0..)|n,i|{spans[i]=.{.offset=off,.values=n};if(i==1 or i==3 or i==10)@memset(w[off..][0..n],1);off+=n;}
    w[0]=1;w[1]=-1;w[2]=-1;w[3]=1;
    var k:[4]f16=undefined;var v:[4]f16=undefined;var h:[2]f32=undefined;var logits:[2]f32=undefined;
    var arena=std.heap.ArenaAllocator.init(std.testing.allocator);defer arena.deinit();
    try forward(arena.allocator(),cfg,&w,&spans,0,0,2,&k,&v,&h,&logits,null);
    try std.testing.expect(logits[0]>1.99 and logits[1] < -1.99);
    try forward(arena.allocator(),cfg,&w,&spans,1,1,2,&k,&v,&h,&logits,null);
    try std.testing.expect(logits[1]>1.99 and logits[0] < -1.99);
    try std.testing.expectError(error.BadPosition,forward(arena.allocator(),cfg,&w,&spans,1,2,2,&k,&v,&h,&logits,null));
}
// Apply final normalizer/readout to actual externally bridged final-layer
// latent; this mirrors the final-layer hook of the Python scene experiment.
pub export fn bard_finalize(cfg:*const Config,w:[*]const f16,wn:usize,s:[*]const Span,sn:usize,pre:[*]const f32,h:[*]f32,logits:[*]f32) callconv(.c) i32 {
    validate(cfg.*,w[0..wn],s[0..sn]) catch return -1;
    const L:usize=cfg.layers;const d:usize=cfg.width;const v:usize=cfg.vocab;
    norm(pre[0..d],tensor(w[0..wn],s[1+9*L],d) catch return -1,tensor(w[0..wn],s[2+9*L],d) catch return -1,h[0..d]);
    linear(h[0..d],tensor(w[0..wn],s[0],v*d) catch return -1,logits[0..v]);return 0;
}
// Embedding-derived ordered candidate representations, identical definition
// (mean and position-weighted mean) to current Python candidate readout.
pub export fn bard_candidate_repr(embed:[*]const f16,vocab:usize,d:usize,tokens:[*]const u32,n:usize,out:[*]f32)callconv(.c)i32{
    if(n==0 or n>65536 or d==0 or d>4096 or vocab==0 or vocab>262144)return -1;
    @memset(out[0..2*d],0);
    const inv:f32=1/@as(f32,@floatFromInt(n));
    for(tokens[0..n],0..)|t,i|{
        if(t>=vocab)return -1;
        const p:f32=if(n==1)-1 else 2*@as(f32,@floatFromInt(i))/@as(f32,@floatFromInt(n-1))-1;
        for(0..d)|j|{const x:f32=@floatCast(embed[@as(usize,t)*d+j]);out[j]+=x*inv;out[d+j]+=x*p*inv;}
    }
    return 0;
}
pub export fn bard_kind_add(kind:[*]const f16,width0:usize,values:[*]const f32,types:[*]const u32,rows:usize,out:[*]f32)callconv(.c)i32{
    if(width0==0 or width0>4096 or rows>65536)return -1;
    for(types[0..rows],0..)|t,i|{
        if(t>=4)return -1;
        for(0..width0)|j|out[i*width0+j]=values[i*width0+j]+@as(f32,@floatCast(kind[@as(usize,t)*width0+j]));
    }
    return 0;
}
pub export fn bard_mean_rows(values:[*]const f32,rows:usize,cols:usize,out:[*]f32)callconv(.c)i32{
    if(rows==0 or rows>65536 or cols==0 or cols>4096)return -1;
    @memset(out[0..cols],0);
    for(0..rows)|i|for(0..cols)|j|{out[j]+=values[i*cols+j];};
    const div=@as(f32,@floatFromInt(rows));for(out[0..cols])|*z|z.*/=div;return 0;
}
pub export fn bard_softmax(values:[*]f32,n:usize)callconv(.c)i32{
    if(n==0 or n>262144)return -1;softmax(values[0..n]);return 0;
}
