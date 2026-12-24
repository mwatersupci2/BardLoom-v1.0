// Deterministic prefix obligation utility, no stylistic or validity inference.
// Full proof-slot discharge/tri-state remains in the experimental Python
// reference until separately ported and verified.
pub export fn bard_prefix_next(candidate:[*]const u32,n:usize,emitted:[*]const u32,m:usize,next:*u32)callconv(.c)i32{
    if(m>n)return 0;
    for(0..m)|i|if(candidate[i]!=emitted[i]){return 0;};
    if(m==n)return 2;
    next.*=candidate[m];return 1;
}
const std=@import("std");
pub const Slot=extern struct{start:u32,end:u32,role:u32};
// Role IDs: 0 unbound/other, 1 actor, 2 predicate, 3 object, 4 modifier.
// Slots and canonical lexical text come from a licensed native proof.
// The decoded token body (control tokens visible, terminal EOS separated)
// is provided by the tokenizer. Never reject base LM generation.
pub export fn bard_obligations(text:[*]const u8,n:usize,decoded:[*]const u8,m:usize,eos_state:u32,canonical_next:u32,slots:[*]const Slot,slot_count:usize,out:[*]f32)callconv(.c)i32{
    if(n>65536 or m>65536 or slot_count>256 or eos_state>2 or canonical_next>1)return -1;
    @memset(out[0..16],0);
    const compatible=if(eos_state==0)std.mem.startsWith(u8,text[0..n],decoded[0..m]) else eos_state==1 and std.mem.eql(u8,text[0..n],decoded[0..m]);
    if(!compatible)return 0;
    out[0]=1;out[1]=@floatFromInt(canonical_next);
    var relation=true;
    for(slots[0..slot_count])|s|{
        if(s.start>=s.end or s.end>n or s.role>4)return -1;
        const status:usize=if(m<=s.start)2 else if(m<s.end)3 else if(m==s.end)4 else 5;
        out[status]+=1;
        if(s.role!=0){
            const i:usize=6+2*(@as(usize,s.role)-1);
            out[i]+=1;
            if(status==5)out[i+1]+=1 else if(s.role<=3){relation=false;}
        }
    }
    out[14]=if(relation)1 else 0;out[15]=if(m==n)1 else 0;
    return 1;
}
test "word boundary does not discharge until following separator"{
    const t="The old knight carries the lantern.";const slots=[_]Slot{.{.start=0,.end=3,.role=0},.{.start=4,.end=7,.role=4},.{.start=8,.end=14,.role=1},.{.start=15,.end=22,.role=2},.{.start=23,.end=26,.role=0},.{.start=27,.end=34,.role=3}};
    var out:[16]f32=undefined;
    try std.testing.expectEqual(@as(i32,1),bard_obligations(t.ptr,t.len,t.ptr,14,0,1,&slots,slots.len,&out));
    try std.testing.expectEqual(@as(f32,0),out[7]);try std.testing.expectEqual(@as(f32,1),out[4]);
    try std.testing.expectEqual(@as(i32,1),bard_obligations(t.ptr,t.len,t.ptr,15,0,1,&slots,slots.len,&out));
    try std.testing.expectEqual(@as(f32,1),out[7]);
    try std.testing.expectEqual(@as(i32,0),bard_obligations(t.ptr,t.len,"Some".ptr,4,0,0,&slots,slots.len,&out));
}
// Exact open-world search-bank encoding used by tri_state_evidence_v1.
// A sampled alternate or absent proof is abstain; reject requires separate,
// trusted scoped ordered-proof certificate, never a search miss.
// label_verdict 0 match, 1 wrong_roles, 2 wrong_modifier, 3 unsupported, 4 no_derivation.
pub export fn bard_typed_search(counts:[*]const u32,total:u32,label_verdict:u32,out:[*]f32)callconv(.c)i32{
    if(label_verdict>=5)return -1;@memset(out[0..35],0);
    for(0..5)|i|{
        if(counts[i]>total)return -1;
        const f:f32=if(total==0)0 else @as(f32,@floatFromInt(counts[i]))/@as(f32,@floatFromInt(total));
        out[i*3+@as(usize,if(counts[i]>0)0 else 1)]=1;
        out[15+i*3]=f;out[15+i*3+1]=1-f;
    }
    out[30+label_verdict]=1;return 0;
}
