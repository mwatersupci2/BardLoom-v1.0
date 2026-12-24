// Reference [1]: Joachim Lambek, "The Mathematics of Sentence Structure,"
// American Mathematical Monthly 65(3), 1958, 154-170, §8.
// https://www.cs.cmu.edu/~fp/courses/15816-f16/misc/Lambek58.pdf
// Ordered nonempty sequence Γ |- A (not a set of words). Identity:
// A |- A. Slash introduction: if Γ,B |- A, then Γ |- A/B;
// backslash introduction: if B,Γ |- A, then Γ |- B\A.
// Product joins adjacent derivable spans. Eliminating cut allows direct
// backward proof search with no exchange/weakening/contraction.
// The explicit fuel/sequence limits are Bard engineering bounds.
// Cut-free associative Lambek calculus (1958 §8, rules (1)–(5)).
// Backslash convention in this module is the paper's argument-left notation:
// backslash(argument, result) represents argument \ result.
// No exchange, contraction, weakening, empty antecedents, or cut rule.
// Bounded search reports abstention rather than false failure if fuel is exhausted.
const std=@import("std");
const ccg=@import("calculus.zig");
const Alloc=std.mem.Allocator;
pub const Type=union(enum){
    atom:[]const u8,
    slash:Pair,
    backslash:Pair,
    product:Pair,
};
pub const Pair=struct{x:*const Type,y:*const Type}; // slash x/y; backslash x\y; product xy.
pub const Rule=enum {identity,slash_right,backslash_right,slash_left,backslash_left,product_left,product_right};
pub const Proof=struct{rule:Rule,ante:[]const *const Type,goal:*const Type,left:?*const Proof=null,right:?*const Proof=null};
pub const Result=union(enum){proved:*const Proof,not_proved,abstain};
const max_seq=40;
pub fn make(a:Alloc,t:Type)!*const Type{const p=try a.create(Type);p.*=t;return p;}
pub fn at(a:Alloc,s:[]const u8)!*const Type{return make(a,.{.atom=s});}
pub fn slash(a:Alloc,x:*const Type,y:*const Type)!*const Type{return make(a,.{.slash=.{.x=x,.y=y}});}
pub fn backslash(a:Alloc,arg:*const Type,res:*const Type)!*const Type{return make(a,.{.backslash=.{.x=arg,.y=res}});}
pub fn product(a:Alloc,x:*const Type,y:*const Type)!*const Type{return make(a,.{.product=.{.x=x,.y=y}});}
fn eq(a:*const Type,b:*const Type)bool{
    return switch(a.*){
        .atom=>|v|b.*==.atom and std.mem.eql(u8,v,b.atom),
        .slash=>|v|b.*==.slash and eq(v.x,b.slash.x) and eq(v.y,b.slash.y),
        .backslash=>|v|b.*==.backslash and eq(v.x,b.backslash.x) and eq(v.y,b.backslash.y),
        .product=>|v|b.*==.product and eq(v.x,b.product.x) and eq(v.y,b.product.y),
    };
}
fn mkProof(a:Alloc,r:Rule,ante:[]const *const Type,goal:*const Type,l:?*const Proof,h:?*const Proof)!Result{
    const p=try a.create(Proof);p.*=.{.rule=r,.ante=try a.dupe(*const Type,ante),.goal=goal,.left=l,.right=h};return .{.proved=p};
}
fn splice(buf:*[max_seq]*const Type,left:[]const *const Type,middle:[]const *const Type,right:[]const *const Type)?[]const *const Type{
    const n=left.len+middle.len+right.len;if(n>max_seq)return null;
    @memcpy(buf[0..left.len],left);@memcpy(buf[left.len..left.len+middle.len],middle);@memcpy(buf[left.len+middle.len..n],right);
    return buf[0..n];
}
// [1] Cut-free search applies the identity, product and residual inference
// rules backwards; every returned proof retains its premises. The order of
// antecedents is preserved. Exhausting resources gives abstain.
fn search(a:Alloc,ante:[]const *const Type,goal:*const Type,fuel:*usize) anyerror!Result{
    if(fuel.*==0 or ante.len>max_seq)return .abstain;
    fuel.*-=1;
    if(ante.len==0)return .not_proved;
    if(ante.len==1 and eq(ante[0],goal))return mkProof(a,.identity,ante,goal,null,null);
    var uncertain=false;
    var seq:[max_seq]*const Type=undefined;
    switch(goal.*){
        .slash=>|f|{
            if(splice(&seq,ante,&.{f.y},&.{}))|p|{
                const r=try search(a,p,f.x,fuel);
                if(r==.proved)return mkProof(a,.slash_right,ante,goal,r.proved,null);
                uncertain=uncertain or r==.abstain;
            }else uncertain=true;
        },
        .backslash=>|f|{
            if(splice(&seq,&.{f.x},ante,&.{}))|p|{
                const r=try search(a,p,f.y,fuel);
                if(r==.proved)return mkProof(a,.backslash_right,ante,goal,r.proved,null);
                uncertain=uncertain or r==.abstain;
            }else uncertain=true;
        },
        .product=>|f|{
            for(1..ante.len)|i|{
                const l=try search(a,ante[0..i],f.x,fuel);
                if(l==.not_proved)continue;
                const r=try search(a,ante[i..],f.y,fuel);
                if(l==.proved and r==.proved)return mkProof(a,.product_right,ante,goal,l.proved,r.proved);
                uncertain=uncertain or l==.abstain or r==.abstain;
            }
        },
        .atom=>{},
    }
    for(ante,0..)|t,i|{
        switch(t.*){
            .product=>|f|{
                if(splice(&seq,ante[0..i],&.{f.x,f.y},ante[i+1..]))|p|{
                    const r=try search(a,p,goal,fuel);
                    if(r==.proved)return mkProof(a,.product_left,ante,goal,r.proved,null);
                    uncertain=uncertain or r==.abstain;
                }else uncertain=true;
            },
            .slash=>|f|{
                // Nonempty contiguous T to the right proves denominator y.
                for(i+2..ante.len+1)|end|{
                    const arg=try search(a,ante[i+1..end],f.y,fuel);
                    if(arg==.not_proved)continue;
                    const p=splice(&seq,ante[0..i],&.{f.x},ante[end..]) orelse {uncertain=true;continue;};
                    const res=try search(a,p,goal,fuel);
                    if(arg==.proved and res==.proved)return mkProof(a,.slash_left,ante,goal,arg.proved,res.proved);
                    uncertain=uncertain or arg==.abstain or res==.abstain;
                }
            },
            .backslash=>|f|{
                // Nonempty contiguous T to the left proves argument x.
                for(0..i)|begin|{
                    const arg=try search(a,ante[begin..i],f.x,fuel);
                    if(arg==.not_proved)continue;
                    const p=splice(&seq,ante[0..begin],&.{f.y},ante[i+1..]) orelse {uncertain=true;continue;};
                    const res=try search(a,p,goal,fuel);
                    if(arg==.proved and res==.proved)return mkProof(a,.backslash_left,ante,goal,arg.proved,res.proved);
                    uncertain=uncertain or arg==.abstain or res==.abstain;
                }
            },
            .atom=>{},
        }
    }
    return if(uncertain) .abstain else .not_proved;
}
pub fn prove(a:Alloc,ante:[]const *const Type,goal:*const Type,budget:usize)!Result{
    var fuel=budget;return search(a,ante,goal,&fuel);
}
// Projection from feature-extended CCG to the paper's basic types. Feature agreement
// is checked separately by the CCG derivation, not claimed by this projection.
pub fn project(a:Alloc,t:*const ccg.Category)anyerror!*const Type{
    return switch(t.*){
        .atom=>|x|at(a,@tagName(x.label)),
        .functor=>|x|if(x.direction==.forward)slash(a,try project(a,x.result),try project(a,x.argument))
          else backslash(a,try project(a,x.argument),try project(a,x.result)),
    };
}
test "Lambek rule examples and non-commutative order"{
    var arena=std.heap.ArenaAllocator.init(std.testing.allocator);defer arena.deinit();const a=arena.allocator();
    const x=try at(a,"x");const y=try at(a,"y");const z=try at(a,"z");
    try std.testing.expect((try prove(a,&.{x},x,1000))==.proved);
    try std.testing.expect((try prove(a,&.{try slash(a,z,y),y},z,1000))==.proved);
    try std.testing.expect((try prove(a,&.{y,try backslash(a,y,z)},z,1000))==.proved);
    try std.testing.expect((try prove(a,&.{try slash(a,z,y),try slash(a,y,x)},try slash(a,z,x),1000))==.proved);
    const xy=try product(a,x,y);
    try std.testing.expect((try prove(a,&.{x},try slash(a,xy,y),1000))==.proved);
    try std.testing.expect((try prove(a,&.{y},try backslash(a,x,xy),1000))==.proved);
    try std.testing.expect((try prove(a,&.{x,y},xy,1000))==.proved);
    try std.testing.expect((try prove(a,&.{xy},xy,1000))==.proved);
    try std.testing.expect((try prove(a,&.{x,y},try product(a,y,x),1000))==.not_proved);
    try std.testing.expect((try prove(a,&.{x,y},x,1000))==.not_proved);
    try std.testing.expect((try prove(a,&.{x},try product(a,x,x),1000))==.not_proved);
    try std.testing.expect((try prove(a,&.{},x,1000))==.not_proved);
    try std.testing.expect((try prove(a,&.{x},x,0))==.abstain);
}

// Bard-derived optimization: abelian interpretation of [1]'s ordered
// algebra. h(atom)=basis vector; h(A·B)=h(A)+h(B);
// h(A/B)=h(A)-h(B); h(B\A)=h(A)-h(B).
// Every implemented sequent rule preserves equality of summed signed
// resources, by substitution into these definitions. The converse fails
// because h forgets order. This is a local necessary-condition lemma,
// not an additional syntactic inference rule from Lambek's paper.
// Necessary resource-balance invariant (abelian projection of the Lambek
// product/residuation algebra). It forgets order and therefore is NEVER a proof.
// Unequal signed atomic multiplicities cannot have a derivation; equal ones
// must still go through the original cut-free search. Null = bounded overflow.
const Balance=struct{atom:[]const u8,value:i16};
fn collectBalance(t:*const Type,sign:i16,buf:*[64]Balance,n:*usize)bool{
    switch(t.*){
        .atom=>|name|{
            for(buf[0..n.*])|*v|if(std.mem.eql(u8,v.atom,name)){v.value+=sign;return true;};
            if(n.*==buf.len)return false;
            buf[n.*]=.{.atom=name,.value=sign};n.*+=1;return true;
        },
        .slash=>|f|return collectBalance(f.x,sign,buf,n) and collectBalance(f.y,-sign,buf,n),
        .backslash=>|f|return collectBalance(f.x,-sign,buf,n) and collectBalance(f.y,sign,buf,n),
        .product=>|f|return collectBalance(f.x,sign,buf,n) and collectBalance(f.y,sign,buf,n),
    }
}
pub fn balanced(ante:[]const *const Type,goal:*const Type)?bool{
    var buf:[64]Balance=undefined;var n:usize=0;
    for(ante)|t|if(!collectBalance(t,1,&buf,&n))return null;
    if(!collectBalance(goal,-1,&buf,&n))return null;
    for(buf[0..n])|v|if(v.value!=0)return false;
    return true;
}
test "signed atomic balance is necessary, not sufficient or order insensitive proof"{
    var arena=std.heap.ArenaAllocator.init(std.testing.allocator);defer arena.deinit();const a=arena.allocator();
    const x=try at(a,"x");const y=try at(a,"y");const z=try at(a,"z");
    const f=try slash(a,z,y);
    try std.testing.expect(balanced(&.{f,y},z).?);
    try std.testing.expect(!balanced(&.{f,x},z).?);
    try std.testing.expect(balanced(&.{y,f},z).?);
    try std.testing.expect((try prove(a,&.{y,f},z,1000))==.not_proved);
}
