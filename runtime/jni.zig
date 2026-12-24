// JNI bridge is deliberately data marshalling only. All model math in Zig.
// JNI 1.4+ fixed function table slots for GetDirectBufferAddress/Capacity;
// verified against installed official JDK jni.h offsets (230 and 231).
const std=@import("std");
const back=@import("backbone.zig");
const head=@import("heads.zig");
const gram=@import("grammar_api.zig");
const Env=*const [*]const ?*const anyopaque;
const Obj=?*anyopaque;
const Buf=struct{ptr:[*]u8,len:usize};
fn buffer(env:Env,o:Obj)?Buf{
    if(o==null)return null;
    const getaddr:*const fn(Env,Obj)callconv(.c)?*anyopaque=@ptrCast(@alignCast(env.*[230] orelse return null));
    const getcap:*const fn(Env,Obj)callconv(.c)i64=@ptrCast(@alignCast(env.*[231] orelse return null));
    const p=getaddr(env,o) orelse return null;const n=getcap(env,o);
    if(n<0)return null;return .{.ptr=@ptrCast(p),.len=@intCast(n)};
}
fn typed(comptime T:type,b:Buf,n:usize)?[*]T{
    if(n>b.len/@sizeOf(T) or @intFromPtr(b.ptr)%@alignOf(T)!=0)return null;
    return @ptrCast(@alignCast(b.ptr));
}
export fn Java_com_everweave_app_bard_NativeHybrid_abiVersion(_:Env,_:Obj)callconv(.c)i32{return 1;}
export fn Java_com_everweave_app_bard_NativeHybrid_grammar(env:Env,_:Obj,req:Obj,n:i32,out:Obj)callconv(.c)i64{
    const r=buffer(env,req) orelse return -1;const o=buffer(env,out) orelse return -1;
    if(n<0 or @as(usize,@intCast(n))>r.len)return -1;
    return gram.bard_grammar_json(r.ptr,@intCast(n),o.ptr,o.len);
}
export fn Java_com_everweave_app_bard_NativeHybrid_step(env:Env,_:Obj,c:Obj,w:Obj,s:Obj,t:i32,p:i32,cap:i32,k:Obj,v:Obj,h:Obj,l:Obj,pre:Obj)callconv(.c)i32{
    const cb=buffer(env,c) orelse return -1;const cfg=(typed(back.Config,cb,1) orelse return -1)[0];
    if(t<0 or p<0 or cap<1 or cfg.width==0 or cfg.width>4096 or cfg.layers>256 or cfg.vocab>262144 or cfg.query_heads==0 or cfg.kv_heads==0 or cap>cfg.context or p>=cap)return -1;
    const wb=buffer(env,w) orelse return -1;const sb=buffer(env,s) orelse return -1;
    const kb=buffer(env,k) orelse return -1;const vb=buffer(env,v) orelse return -1;const hb=buffer(env,h) orelse return -1;const lb=buffer(env,l) orelse return -1;const pb=buffer(env,pre) orelse return -1;
    const wn=wb.len/2;const sn=sb.len/@sizeOf(back.Span);const kn=@as(usize,cfg.layers)*@as(usize,@intCast(cap))*@as(usize,cfg.kv_heads)*(@as(usize,cfg.width)/cfg.query_heads);
    if(kb.len!=kn*2 or vb.len!=kn*2)return -1;
    return back.bard_backbone_step(&cfg,typed(f16,wb,wn) orelse return -1,wn,typed(back.Span,sb,sn) orelse return -1,sn,@intCast(t),@intCast(p),@intCast(cap),typed(f16,kb,kn) orelse return -1,typed(f16,vb,kn) orelse return -1,kn,typed(f32,hb,cfg.width) orelse return -1,typed(f32,lb,cfg.vocab) orelse return -1,typed(f32,pb,cfg.width) orelse return -1);
}
export fn Java_com_everweave_app_bard_NativeHybrid_finalizeHidden(env:Env,_:Obj,c:Obj,w:Obj,s:Obj,pre:Obj,h:Obj,l:Obj)callconv(.c)i32{
    const cb=buffer(env,c) orelse return -1;const cfg=(typed(back.Config,cb,1) orelse return -1)[0];
    const wb=buffer(env,w) orelse return -1;const sb=buffer(env,s) orelse return -1;const pb=buffer(env,pre) orelse return -1;const hb=buffer(env,h) orelse return -1;const lb=buffer(env,l) orelse return -1;
    const wn=wb.len/2;const sn=sb.len/@sizeOf(back.Span);
    return back.bard_finalize(&cfg,typed(f16,wb,wn) orelse return -1,wn,typed(back.Span,sb,sn) orelse return -1,sn,typed(f32,pb,cfg.width) orelse return -1,typed(f32,hb,cfg.width) orelse return -1,typed(f32,lb,cfg.vocab) orelse return -1);
}
// op=1 writer, 2 cross, 3 length, 4 selector, 5 tri-state. Inputs
// are direct buffers; missing or undersized buffers fail explicitly.
export fn Java_com_everweave_app_bard_NativeHybrid_head(env:Env,_:Obj,op:i32,w:Obj,s:Obj,h:Obj,b:Obj,c:Obj,d:Obj,out:Obj)callconv(.c)i32{
    const wb=buffer(env,w) orelse return -1;const sb=buffer(env,s) orelse return -1;const hb=buffer(env,h) orelse return -1;const ob=buffer(env,out) orelse return -1;
    const wn=wb.len/2;const sn=sb.len/@sizeOf(back.Span);const ww=typed(f16,wb,wn) orelse return -1;const ss=typed(back.Span,sb,sn) orelse return -1;
    const hh=typed(f32,hb,768) orelse return -1;
    if(op==1)return head.bard_writer(ww,wn,ss,sn,hh,typed(f32,ob,768) orelse return -1);
    const bb=buffer(env,b) orelse return -1;
    if(op==2 or op==3){
        if(bb.len%3072!=0)return -1;const rows=bb.len/3072;
        const x=typed(f32,bb,rows*768) orelse return -1;
        return if(op==2)head.bard_cross(ww,wn,ss,sn,hh,x,rows,typed(f32,ob,768) orelse return -1) else head.bard_length(ww,wn,ss,sn,hh,x,rows,typed(f32,ob,4) orelse return -1);
    }
    const cc=buffer(env,c) orelse return -1;
    if(op==5)return head.bard_tri_state(ww,wn,ss,sn,hh,typed(f32,bb,1536) orelse return -1,typed(f32,cc,35) orelse return -1,typed(f32,ob,3) orelse return -1);
    if(op==4){const dd=buffer(env,d) orelse return -1;return head.bard_selector(ww,wn,ss,sn,hh,typed(f32,bb,2304) orelse return -1,typed(f32,cc,9) orelse return -1,typed(f32,dd,4) orelse return -1,typed(f32,ob,8) orelse return -1);}
    return -1;
}
export fn Java_com_everweave_app_bard_NativeHybrid_reader(env:Env,_:Obj,w:Obj,s:Obj,embed:Obj,h:Obj,mat:Obj,reps:Obj,features:Obj,valid:Obj,next:Obj,n:i32,mixed:Obj,neural:Obj,gate:Obj)callconv(.c)i32{
    if(n<0 or n>256)return -1;const nn:usize=@intCast(n);
    const wb=buffer(env,w) orelse return -1;const sb=buffer(env,s) orelse return -1;const eb=buffer(env,embed) orelse return -1;
    const hb=buffer(env,h) orelse return -1;const mb=buffer(env,mat) orelse return -1;const rb=buffer(env,reps) orelse return -1;const fb=buffer(env,features) orelse return -1;
    const vb=buffer(env,valid) orelse return -1;const nb=buffer(env,next) orelse return -1;const xb=buffer(env,mixed) orelse return -1;const yb=buffer(env,neural) orelse return -1;const gb=buffer(env,gate) orelse return -1;
    const wn=wb.len/2;const sn=sb.len/@sizeOf(back.Span);
    return head.bard_reader(typed(f16,wb,wn) orelse return -1,wn,typed(back.Span,sb,sn) orelse return -1,sn,typed(f16,eb,8192*768) orelse return -1,typed(f32,hb,768) orelse return -1,typed(f32,mb,2) orelse return -1,typed(f32,rb,nn*1536) orelse return -1,typed(f32,fb,nn*11) orelse return -1,typed(u8,vb,nn) orelse return -1,typed(u32,nb,nn) orelse return -1,nn,typed(f32,xb,8192) orelse return -1,typed(f32,yb,8192) orelse return -1,&(typed(f32,gb,1) orelse return -1)[0]);
}
// Portable support operations for Kotlin; math stays in native.
export fn Java_com_everweave_app_bard_NativeHybrid_candidateRepr(env:Env,_:Obj,embed:Obj,tokens:Obj,n:i32,out:Obj)callconv(.c)i32{
    if(n<1 or n>65536)return -1;
    const e=buffer(env,embed) orelse return -1;const t=buffer(env,tokens) orelse return -1;const o=buffer(env,out) orelse return -1;
    return back.bard_candidate_repr(typed(f16,e,8192*768) orelse return -1,8192,768,typed(u32,t,@intCast(n)) orelse return -1,@intCast(n),typed(f32,o,1536) orelse return -1);
}
export fn Java_com_everweave_app_bard_NativeHybrid_kindAdd(env:Env,_:Obj,kind:Obj,m:Obj,types:Obj,rows:i32,out:Obj)callconv(.c)i32{
    if(rows<1 or rows>65536)return -1;const n:usize=@intCast(rows);
    const k=buffer(env,kind) orelse return -1;const b=buffer(env,m) orelse return -1;const t=buffer(env,types) orelse return -1;const o=buffer(env,out) orelse return -1;
    return back.bard_kind_add(typed(f16,k,4*768) orelse return -1,768,typed(f32,b,n*768) orelse return -1,typed(u32,t,n) orelse return -1,n,typed(f32,o,n*768) orelse return -1);
}
export fn Java_com_everweave_app_bard_NativeHybrid_meanRows(env:Env,_:Obj,values:Obj,rows:i32,cols:i32,out:Obj)callconv(.c)i32{
    if(rows<1 or rows>65536 or cols<1 or cols>4096)return -1;const n:usize=@intCast(rows);const d:usize=@intCast(cols);
    const b=buffer(env,values) orelse return -1;const o=buffer(env,out) orelse return -1;
    return back.bard_mean_rows(typed(f32,b,n*d) orelse return -1,n,d,typed(f32,o,d) orelse return -1);
}
export fn Java_com_everweave_app_bard_NativeHybrid_softmax(env:Env,_:Obj,values:Obj,n:i32)callconv(.c)i32{
    if(n<1 or n>262144)return -1;const b=buffer(env,values) orelse return -1;return back.bard_softmax(typed(f32,b,@intCast(n)) orelse return -1,@intCast(n));
}
const frontier=@import("frontier.zig");
export fn Java_com_everweave_app_bard_NativeHybrid_typedSearch(env:Env,_:Obj,counts:Obj,total:i32,label:i32,out:Obj)callconv(.c)i32{
    if(total<0 or label<0 or label>4)return -1;
    const c=buffer(env,counts) orelse return -1;const o=buffer(env,out) orelse return -1;
    return frontier.bard_typed_search(typed(u32,c,5) orelse return -1,@intCast(total),@intCast(label),typed(f32,o,35) orelse return -1);
}
export fn Java_com_everweave_app_bard_NativeHybrid_obligations(env:Env,_:Obj,text:Obj,textN:i32,decoded:Obj,decodedN:i32,eosState:i32,canonicalNext:i32,slots:Obj,slotN:i32,out:Obj)callconv(.c)i32{
    if(textN<0 or decodedN<0 or eosState<0 or eosState>2 or canonicalNext<0 or canonicalNext>1 or slotN<0 or slotN>256)return -1;
    const t=buffer(env,text) orelse return -1;const d=buffer(env,decoded) orelse return -1;const s=buffer(env,slots) orelse return -1;const o=buffer(env,out) orelse return -1;
    const tn:usize=@intCast(textN);const dn:usize=@intCast(decodedN);const sn:usize=@intCast(slotN);
    if(tn>t.len or dn>d.len)return -1;
    return frontier.bard_obligations(t.ptr,tn,d.ptr,dn,@intCast(eosState),@intCast(canonicalNext),typed(frontier.Slot,s,sn) orelse return -1,sn,typed(f32,o,16) orelse return -1);
}
