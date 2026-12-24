// Exact topology of the learned small hybrid modules. FP16 weight tensors,
// FP32 accumulators. Ordered spans are generated from the frozen manifest.
// No fixed prose preferences, no canonical engine mutations.
const std=@import("std");
const math=@import("backbone.zig");
const A=std.mem.Allocator;
const Span=math.Span;
const width=768;
const rank=48;
const V=8192;
const Pack=struct{
    w:[]const f16,s:[]const Span,
    fn get(p:Pack,i:usize,n:usize)![]const f16{
        if(i>=p.s.len)return error.Shape;
        const t=p.s[i];if(t.values!=n or t.offset>p.w.len or t.values>p.w.len-t.offset)return error.Shape;
        return p.w[@intCast(t.offset)..][0..n];
    }
};
fn lin(p:Pack,x:[]const f32,y:[]f32,idx:usize,bias:bool)!void{
    math.linear(x,try p.get(idx,x.len*y.len),y);
    if(bias)for(y,try p.get(idx+1,y.len))|*z,b|{z.*+=@as(f32,@floatCast(b));};
}
fn lnlin(a:A,p:Pack,x:[]const f32,y:[]f32,idx:usize,activation:bool)!void{
    const n=try a.alloc(f32,x.len);
    math.norm(x,try p.get(idx,x.len),try p.get(idx+1,x.len),n);
    try lin(p,n,y,idx+2,true);
    if(activation)for(y)|*v|{v.*=math.gelu(v.*);};
}
fn cat(a:A,parts:[]const []const f32)![]f32{
    var n:usize=0;for(parts)|x|n+=x.len;
    const y=try a.alloc(f32,n);var j:usize=0;
    for(parts)|x|{@memcpy(y[j..][0..x.len],x);j+=x.len;}
    return y;
}
fn sigmoid(x:f32)f32{return if(x>=0)1/(1+@exp(-x)) else @exp(x)/(1+@exp(x));}
fn tanh(x:f32)f32{return 2*sigmoid(2*x)-1;}
// Writer adapter down/up residual, span order down.weight, up.weight.
pub fn writer(p:Pack,x:[]const f32,y:[]f32)!void{
    if(x.len!=width or y.len!=width)return error.Shape;
    var a:[32]f32=undefined;try lin(p,x,&a,0,false);try lin(p,&a,y,1,false);
    for(y,x)|*r,t|r.*+=t;
}
// Bidirectional scene bridge: pass game_to_prose or prose_to_game spans
// (kind table is applied by caller to the correct query/memory according to
// SceneBridge.to_prose/to_game). 4 heads of 32 dimensions, inner 128.
pub fn cross(a:A,p:Pack,x:[]const f32,memory:[]const f32,y:[]f32)!void{
    if(x.len!=width or y.len!=width or memory.len==0 or memory.len%width!=0)return error.Shape;
    const n=memory.len/width;if(n>65536)return error.Shape;
    var hx:[width]f32=undefined;var hn:[width]f32=undefined;var q:[128]f32=undefined;
    math.norm(x,try p.get(0,width),try p.get(1,width),&hx);
    try lin(p,&hx,&q,4,false);
    const keys=try a.alloc(f32,n*128);const values=try a.alloc(f32,n*128);
    for(0..n)|i|{
        math.norm(memory[i*width..][0..width],try p.get(2,width),try p.get(3,width),&hn);
        try lin(p,&hn,keys[i*128..][0..128],5,false);try lin(p,&hn,values[i*128..][0..128],6,false);
    }
    const scores=try a.alloc(f32,n);var ctx:[128]f32=@splat(0);
    for(0..4)|h|{
        for(scores,0..)|*s,i|s.*=math.dot32(q[h*32..][0..32],keys[i*128+h*32..][0..32])/@sqrt(@as(f32,32));
        math.softmax(scores);
        for(scores,0..)|s,i|for(ctx[h*32..][0..32],values[i*128+h*32..][0..32])|*z,v|{z.*+=s*v;};
    }
    try lin(p,&ctx,y,7,false);
    const g=sigmoid(@floatCast((try p.get(8,1))[0]));
    for(y,x)|*z,v|z.*=v+g*z.*;
}
// N head with actual learned Q/K/V and output MLP. Four length-count logits.
pub fn length(a:A,p:Pack,h:[]const f32,beat:[]const f32,out:[]f32)!void{
    if(h.len!=width or out.len!=4 or beat.len==0 or beat.len%width!=0)return error.Shape;
    const n=beat.len/width;if(n>65536)return error.Shape;
    var q:[rank]f32=undefined;try lnlin(a,p,h,&q,0,false);
    const vals=try a.alloc(f32,n*rank);const s=try a.alloc(f32,n);
    for(0..n)|i|{
        var k:[rank]f32=undefined;const t=beat[i*width..][0..width];
        try lnlin(a,p,t,&k,4,false);try lnlin(a,p,t,vals[i*rank..][0..rank],8,false);
        s[i]=math.dot32(&q,&k)/@sqrt(@as(f32,rank));
    }
    math.softmax(s);var ctx:[rank]f32=@splat(0);
    for(s,0..)|v,i|for(&ctx,vals[i*rank..][0..rank])|*z,x|{z.*+=v*x;};
    var x:[rank]f32=undefined;try lin(p,try cat(a,&.{&q,&ctx}),&x,12,true);
    for(&x)|*v|v.*=math.gelu(v.*);
    try lin(p,&x,out,14,true);
}
// Conditioned descriptor-subset selector, exact eight subset hypotheses.
// Priorities are explicit scene features, not handcrafted writing scores.
pub fn selector(a:A,p:Pack,h:[]const f32,words:[]const f32,priority:[]const f32,n:[]const f32,out:[]f32)!void{
    if(h.len!=width or words.len!=3*width or priority.len!=9 or n.len!=4 or out.len!=8)return error.Shape;
    var context:[64]f32=undefined;try lnlin(a,p,h,&context,0,true);
    var options:[3][32]f32=undefined;
    for(0..3)|i|{
        var lex:[24]f32=undefined;try lnlin(a,p,words[i*width..][0..width],&lex,4,true);
        try lin(p,try cat(a,&.{&lex,priority[i*3..][0..3]}),&options[i],8,true);
        for(&options[i])|*v|v.*=math.gelu(v.*);
    }
    for(0..8)|m|{
        var sub:[32]f32=@splat(0);var pr:[3]f32=@splat(0);var ct:[4]f32=@splat(0);
        for(0..3)|i|if(m&(@as(usize,1)<<@as(u6,@intCast(i)))!=0){
            for(&sub,options[i])|*z,v|z.*+=v;
            for(&pr,priority[i*3..][0..3])|*z,v|z.*+=v;
        };
        ct[@popCount(m)]=1;
        var x:[96]f32=undefined;try lin(p,try cat(a,&.{&context,n,&sub,&pr,&ct}),&x,10,true);
        for(&x)|*v|v.*=math.gelu(v.*);
        try lin(p,&x,out[m..][0..1],12,true);
    }
}
// Separately trained tri-state decision head; not part of 20-pass reader.
pub fn tri(a:A,p:Pack,h:[]const f32,c:[]const f32,e:[]const f32,out:[]f32)!void{
    if(h.len!=width or c.len!=2*width or e.len!=35 or out.len!=3)return error.Shape;
    var x:[32]f32=undefined;var y:[32]f32=undefined;var z:[64]f32=undefined;
    try lnlin(a,p,h,&x,0,true);try lnlin(a,p,c,&y,4,true);
    try lin(p,try cat(a,&.{&x,&y,e}),&z,8,true);for(&z)|*v|v.*=math.gelu(v.*);
    try lin(p,&z,out,10,true);
}
// PilotReader.parts from the trained 20-pass experiment. At most 256 candidates.
// Valid prefix mask and next token IDs are supplied by proof frontier; abstain
// from copy if no viable prefix, not from base LM. No style ranking in Zig.
pub fn reader(a:A,p:Pack,embed:[]const f16,h:[]const f32,mat:[]const f32,reps:[]const f32,features:[]const f32,valid:[]const u8,next:[]const u32,mixed:[]f32,neural:[]f32,gate:*f32)!void{
    const n=valid.len;if(n>256 or h.len!=width or mat.len!=2 or reps.len!=n*2*width or features.len!=n*11 or next.len!=n or mixed.len!=V or neural.len!=V or embed.len!=V*width)return error.Shape;
    var q:[rank]f32=undefined;try lin(p,try cat(a,&.{h,mat}),&q,0,true);
    const scores=try a.alloc(f32,n);const values=try a.alloc(f32,n*rank);var any=false;
    for(0..n)|i|{
        const bank=try cat(a,&.{reps[i*2*width..][0..2*width],features[i*11..][0..11]});
        var k:[rank]f32=undefined;try lin(p,bank,&k,2,true);
        try lin(p,bank,values[i*rank..][0..rank],4,true);
        for(&k)|*x|x.*=tanh(x.*);for(values[i*rank..][0..rank])|*x|x.*=tanh(x.*);
        if(valid[i]!=0){if(next[i]>=V)return error.Shape;any=true;scores[i]=math.dot32(&q,&k)/@sqrt(@as(f32,rank));}else scores[i]=-std.math.inf(f32);
    }
    var ctx:[rank]f32=@splat(0);@memset(mixed,0);
    if(any){
        math.softmax(scores);
        for(scores,0..)|s,i|if(valid[i]!=0){
            for(&ctx,values[i*rank..][0..rank])|*z,v|z.*+=s*v;
            mixed[next[i]]+=s;
        };
    }
    var adaptation:[rank]f32=undefined;var residual:[width]f32=undefined;var candidate:[width]f32=undefined;
    try lnlin(a,p,h,&adaptation,9,true);
    try lin(p,&adaptation,&residual,13,false);try lin(p,&ctx,&candidate,6,false);
    for(&residual,h,candidate)|*z,v,c|z.*+=v+c;
    math.linear(&residual,embed,neural);math.softmax(neural);
    var raw:[1]f32=undefined;try lin(p,try cat(a,&.{h,&ctx,mat}),&raw,7,true);
    gate.*=if(any)sigmoid(raw[0]) else 0;
    for(mixed,neural)|*z,v|z.*=(1-gate.*)*v+gate.* * z.*;
}
fn pack(w:[*]const f16,wn:usize,s:[*]const Span,sn:usize)Pack{return .{.w=w[0..wn],.s=s[0..sn]};}
pub export fn bard_writer(w:[*]const f16,wn:usize,s:[*]const Span,sn:usize,x:[*]const f32,y:[*]f32)callconv(.c)i32{
    writer(pack(w,wn,s,sn),x[0..width],y[0..width]) catch return -1;return 0;
}
pub export fn bard_cross(w:[*]const f16,wn:usize,s:[*]const Span,sn:usize,x:[*]const f32,m:[*]const f32,rows:usize,y:[*]f32)callconv(.c)i32{
    if(rows==0 or rows>65536)return -1;var arena=std.heap.ArenaAllocator.init(std.heap.page_allocator);defer arena.deinit();
    cross(arena.allocator(),pack(w,wn,s,sn),x[0..width],m[0..rows*width],y[0..width]) catch return -1;return 0;
}
pub export fn bard_length(w:[*]const f16,wn:usize,s:[*]const Span,sn:usize,h:[*]const f32,b:[*]const f32,rows:usize,y:[*]f32)callconv(.c)i32{
    if(rows==0 or rows>65536)return -1;var arena=std.heap.ArenaAllocator.init(std.heap.page_allocator);defer arena.deinit();
    length(arena.allocator(),pack(w,wn,s,sn),h[0..width],b[0..rows*width],y[0..4]) catch return -1;return 0;
}
pub export fn bard_selector(w:[*]const f16,wn:usize,s:[*]const Span,sn:usize,h:[*]const f32,words:[*]const f32,priorities:[*]const f32,n:[*]const f32,y:[*]f32)callconv(.c)i32{
    var arena=std.heap.ArenaAllocator.init(std.heap.page_allocator);defer arena.deinit();
    selector(arena.allocator(),pack(w,wn,s,sn),h[0..width],words[0..3*width],priorities[0..9],n[0..4],y[0..8]) catch return -1;return 0;
}
pub export fn bard_tri_state(w:[*]const f16,wn:usize,s:[*]const Span,sn:usize,h:[*]const f32,c:[*]const f32,e:[*]const f32,y:[*]f32)callconv(.c)i32{
    var arena=std.heap.ArenaAllocator.init(std.heap.page_allocator);defer arena.deinit();
    tri(arena.allocator(),pack(w,wn,s,sn),h[0..width],c[0..2*width],e[0..35],y[0..3]) catch return -1;return 0;
}
pub export fn bard_reader(w:[*]const f16,wn:usize,s:[*]const Span,sn:usize,embed:[*]const f16,h:[*]const f32,mat:[*]const f32,reps:[*]const f32,features:[*]const f32,valid:[*]const u8,next:[*]const u32,n:usize,mixed:[*]f32,neural:[*]f32,gate:*f32)callconv(.c)i32{
    if(n>256)return -1;var arena=std.heap.ArenaAllocator.init(std.heap.page_allocator);defer arena.deinit();
    reader(arena.allocator(),pack(w,wn,s,sn),embed[0..V*width],h[0..width],mat[0..2],reps[0..n*2*width],features[0..n*11],valid[0..n],next[0..n],mixed[0..V],neural[0..V],gate) catch return -1;return 0;
}
