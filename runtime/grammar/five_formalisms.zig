// Independent bounded realizers over an identical multiset of surface words.
// Original experimental fragments inspired by the cited formalisms; not copies
// of, nor full replacements for, complete English grammar implementations.
const std=@import("std");
const calc=@import("calculus.zig");
const lam=@import("lambek.zig");
const ccg=@import("compiler.zig");
const sf=@import("semantic_features.zig");
const Alloc=std.mem.Allocator;
const max_words=8;
const Mask=u16;
const Kind=enum{noun,pronoun,det,adj,verb,conj,adv_pre,adv_post};
const Tag=struct{kind:Kind,num:Mask=0,person:Mask=0,case:Mask=0,arity:u8=0};
pub const W=struct{word:[]const u8,types:[]const *const calc.Category,tags:[]const Tag};
pub const Result=struct{state:enum{derived,not_derived,abstain},words:[max_words][]const u8=undefined,n:usize=0,trace:[]const u8="",attempts:usize=0};
fn isAtom(x:*const calc.Category,l:calc.Label)bool{return x.*==.atom and x.atom.label==l;}
fn feat(t:*const calc.Category,i:usize)Mask{
    const allowed=[_]Mask{(@as(Mask,1)<<1)|(@as(Mask,1)<<2),(@as(Mask,1)<<3)|(@as(Mask,1)<<4)|(@as(Mask,1)<<5),(@as(Mask,1)<<6)|(@as(Mask,1)<<7),@as(Mask,1)<<8};
    return switch(t.atom.features[i]){.absent=>0,.value=>|x|@as(Mask,1)<<@as(u4,@intCast(x)),.variable=>allowed[i]};
}
fn tag(t:*const calc.Category)?Tag{
    if(isAtom(t,.N))return .{.kind=.noun,.num=feat(t,0),.person=@as(Mask,1)<<5};
    if(isAtom(t,.NP))return .{.kind=.pronoun,.num=feat(t,0),.person=feat(t,1),.case=feat(t,2)};
    if(t.*!=.functor)return null;
    const f=t.functor;
    // [2] restricted finite VP modifier: VP/VP (pre) or VP\VP (post).
    // Both identical VPs retain their agreement and finite features.
    if(f.result.*==.functor and f.argument.*==.functor and
       f.result.functor.direction==.backward and isAtom(f.result.functor.result,.S) and
       isAtom(f.result.functor.argument,.NP) and calc.equal(f.result,f.argument))
        return .{.kind=if(f.direction==.forward).adv_pre else .adv_post};
    if(f.direction==.forward and isAtom(f.result,.NP) and isAtom(f.argument,.N))return .{.kind=.det,.num=feat(f.argument,0)};
    if(f.direction==.forward and isAtom(f.result,.N) and isAtom(f.argument,.N))return .{.kind=.adj,.num=feat(f.argument,0)};
    if(f.direction==.backward and isAtom(f.result,.S) and isAtom(f.argument,.NP))return .{.kind=.verb,.num=feat(f.argument,0),.person=feat(f.argument,1),.arity=1};
    if(f.direction==.forward and f.result.*==.functor and f.result.functor.direction==.backward and isAtom(f.result.functor.result,.S) and isAtom(f.result.functor.argument,.NP) and isAtom(f.argument,.NP))
        return .{.kind=.verb,.num=feat(f.result.functor.argument,0),.person=feat(f.result.functor.argument,1),.arity=2};
    if(f.direction==.forward and isAtom(f.argument,.S) and f.result.*==.functor and f.result.functor.direction==.backward and isAtom(f.result.functor.result,.S) and isAtom(f.result.functor.argument,.S))return .{.kind=.conj};
    return null;
}
pub fn lookup(a:Alloc,lex:[]const ccg.Word,bag:[]const []const u8)!?[]W{
    if(bag.len==0 or bag.len>max_words)return null;
    const ws=try a.alloc(W,bag.len);
    for(bag,0..)|word,i|{
        var found:?ccg.Word=null;
        for(lex)|entry|if(std.ascii.eqlIgnoreCase(entry.name,word)){found=entry;break;};
        const e=found orelse return null;
        var tags:std.ArrayList(Tag)=.empty;
        for(e.types.items)|t|if(tag(t))|x|{try tags.append(a,x);};
        ws[i]=.{.word=e.name,.types=e.types.items,.tags=try tags.toOwnedSlice(a)};
    }
    return ws;
}
fn has(w:W,k:Kind)bool{for(w.tags)|t|if(t.kind==k)return true;return false;}
fn result(a:Alloc,ws:[]const W,trace:[]const u8,attempts:usize)!Result{
    var r=Result{.state=.derived,.n=ws.len,.trace=try a.dupe(u8,trace),.attempts=attempts};
    for(ws,0..)|w,i|r.words[i]=w.word;
    return r;
}
const Perm=struct{
    n:usize,base:[max_words]W=undefined,ids:[max_words]usize=undefined,done:bool=false,first:bool=true,
    fn init(ws:[]const W,seed:u64)Perm{
        var p=Perm{.n=ws.len};
        @memcpy(p.base[0..ws.len],ws);
        var rng=std.Random.DefaultPrng.init(seed);
        rng.random().shuffle(W,p.base[0..p.n]);
        for(0..p.n)|i|p.ids[i]=i;
        return p;
    }
    fn next(p:*Perm,out:*[max_words]W)bool{
        if(p.done)return false;
        if(!p.first){
            if(p.n<2){p.done=true;return false;}
            var i=p.n-2;
            while(p.ids[i]>=p.ids[i+1]){
                if(i==0){p.done=true;return false;}i-=1;
            }
            var j=p.n-1;while(p.ids[j]<=p.ids[i])j-=1;
            std.mem.swap(usize,&p.ids[i],&p.ids[j]);
            std.mem.reverse(usize,p.ids[i+1..p.n]);
        }
        p.first=false;
        for(0..p.n)|i|out[i]=p.base[p.ids[i]];
        return true;
    }
};
// Formal basis [1]: Joachim Lambek, "The Mathematics of Sentence Structure,"
// American Mathematical Monthly 65(3), 1958, 154-170, §§1, 3, 8.
// Primary paper: https://www.cs.cmu.edu/~fp/courses/15816-f16/misc/Lambek58.pdf
// In the associative noncommutative calculus, ordered antecedent Γ |- A is
// justified by identity and the left/right rules for /, \, and product.
// In Lambek's argument-left notation: A/B, B |- A; B, B\A |- A.
// The implementation grounds finite feature alternatives, enumerates word
// orders as an OUTER generator, then independently proves each ordered
// sequence. Signed-balancing only rejects impossible resources; it never
// establishes provability. Grounding, seed selection, fuel and span limits
// are our additions, not results claimed by Lambek. See lambek.zig.
// A failed bounded search means abstention, not proof of ungrammaticality.
// 1. Direct Lambek sequent calculus on ground feature-bearing atoms.
// Feature disjunction is expanded to finite ground alternatives, so proof
// search is independent of the CCG chart. No projected bare-type shortcut.
fn collectDomains(t:*const calc.Category,masks:*[32]Mask,used:*[32]bool)void{
    const dom=[_]Mask{6,56,192,256};
    switch(t.*){
        .atom=>|x|for(x.features,0..)|f,i|{if(f==.variable){const v=f.variable;if(!used[v]){masks[v]=dom[i];used[v]=true;}else masks[v]&=dom[i];}},
        .functor=>|x|{collectDomains(x.result,masks,used);collectDomains(x.argument,masks,used);},
    }
}
fn ground(a:Alloc,t:*const calc.Category,values:*const [32]u8)anyerror!*const lam.Type{
    return switch(t.*){
        .atom=>|x|blk:{
            var f:[4]u8=undefined;
            for(x.features,0..)|v,i|f[i]=switch(v){.absent=>0,.value=>|n|n,.variable=>|n|values[n]};
            const name=try std.fmt.allocPrint(a,"{s}:{d}:{d}:{d}:{d}",.{@tagName(x.label),f[0],f[1],f[2],f[3]});
            break :blk try lam.at(a,name);
        },
        .functor=>|x|if(x.direction==.forward)lam.slash(a,try ground(a,x.result,values),try ground(a,x.argument,values)) else lam.backslash(a,try ground(a,x.argument,values),try ground(a,x.result,values)),
    };
}
fn expand(a:Alloc,t:*const calc.Category,masks:*const [32]Mask,used:*const [32]bool,values:*[32]u8,pos:usize,out:*std.ArrayList(*const lam.Type))anyerror!void{
    var i=pos;while(i<32 and !used[i])i+=1;
    if(i==32){try out.append(a,try ground(a,t,values));return;}
    for(1..9)|v|{
        if(masks[i]&(@as(Mask,1)<<@as(u4,@intCast(v)))!=0){
            values[i]=@intCast(v);try expand(a,t,masks,used,values,i+1,out);
        }
    }
}
fn grounded(a:Alloc,w:W)![]const *const lam.Type{
    var out:std.ArrayList(*const lam.Type)=.empty;
    for(w.types)|t|{
        var masks:[32]Mask=@splat(0);var used:[32]bool=@splat(false);var values:[32]u8=@splat(0);
        collectDomains(t,&masks,&used);try expand(a,t,&masks,&used,&values,0,&out);
    }
    return out.toOwnedSlice(a);
}
fn countProof(p:*const lam.Proof)usize{return 1+(if(p.left)|l|countProof(l)else 0)+(if(p.right)|r|countProof(r)else 0);}
fn lamTry(a:Alloc,cats:[]const []const *const lam.Type,seq:*[max_words]*const lam.Type,i:usize,goal:*const lam.Type,fuel:*usize,scan:*usize,uncertain:*bool)anyerror!?usize{
    if(fuel.*==0 or scan.*==0){uncertain.*=true;return null;}
    if(i==cats.len){
        scan.*-=1;
        // Sound negative filter: unbalanced atomic resources are impossible.
        // A positive balance is not sufficient: always use the cut-free verifier.
        if(lam.balanced(seq[0..cats.len],goal))|b|if(!b)return null;
        fuel.*-=1;
        var temp=std.heap.ArenaAllocator.init(a);defer temp.deinit();
        const r=try lam.prove(temp.allocator(),seq[0..cats.len],goal,1000);
        if(r==.proved)return countProof(r.proved);
        if(r==.abstain)uncertain.*=true;
        return null;
    }
    for(cats[i])|t|{seq[i]=t;if(try lamTry(a,cats,seq,i+1,goal,fuel,scan,uncertain))|v|return v;}
    return null;
}
pub fn lambek(a:Alloc,ws:[]const W,seed:u64)!Result{
    var p=Perm.init(ws,seed^0x11);var w:[max_words]W=undefined;var tries:usize=0;var fuel:usize=4096;var scan:usize=200000;var uncertain=false;
    var rootArena=std.heap.ArenaAllocator.init(a);defer rootArena.deinit();const rootA=rootArena.allocator();
    const goal=try lam.at(rootA,"S:0:0:0:8");
    while(p.next(&w)){
        if(tries==(if(ws.len<=6) @as(usize,720) else @as(usize,512)) or fuel==0 or scan==0){uncertain=true;break;}tries+=1;
        var local=std.heap.ArenaAllocator.init(a);defer local.deinit();const b=local.allocator();
        var options:[max_words][]const *const lam.Type=undefined;
        for(w[0..ws.len],0..)|word,i|options[i]=try grounded(b,word);
        var seq:[max_words]*const lam.Type=undefined;
        if(try lamTry(b,options[0..ws.len],&seq,0,goal,&fuel,&scan,&uncertain))|steps|{
            const t=try std.fmt.allocPrint(b,"Cut-free ordered sequent to grounded sentence; {d} proof nodes; signed atom-balance negative filter; no exchange/weakening/contraction/cut.",.{steps});
            return result(a,w[0..ws.len],t,tries);
        }
    }
    return .{.state=if(uncertain).abstain else .not_derived,.attempts=tries,.trace="No ground sequent found in allowed search."};
}
// Formal basis [2]: Jason Baldridge and Geert-Jan M. Kruijff, "Multi-Modal
// Combinatory Categorial Grammar," EACL 2003, §2, pp. 212-213.
// Primary paper: https://aclanthology.org/E03-1036/
// The bounded fragment uses standard CCG application and harmonic B
// composition, with argument-rightmost notation:
//   FA: (X/Y) Y -> X;       BA: Y (X\Y) -> X
//   FC: (X/Y)(Y/Z) -> X/Z;  BC: (Y\Z)(X\Y) -> X\Z.
// Each combine requires compatible features. compiler.zig builds the chart;
// calculus.zig implements the four rules. Our seed, lexical categories,
// score and chart limits are local; no type raising, crossed composition,
// generalized substitution or multimodal slash restrictions are implemented.
// 2. CCG chart with directional application and optional harmonic composition.
pub fn categorial(a:Alloc,ws:[]const W,seed:u64)!Result{
    var p=Perm.init(ws,seed^0x22);var w:[max_words]W=undefined;var tries:usize=0;var uncertain=false;
    while(p.next(&w)){
        if(tries==512){uncertain=true;break;}tries+=1;
        var local=std.heap.ArenaAllocator.init(a);defer local.deinit();const b=local.allocator();
        var slots:[max_words][]const ccg.Choice=undefined;
        for(w[0..ws.len],0..)|x,i|{
            const list=try b.alloc(ccg.Choice,x.types.len);
            for(list,x.types)|*v,t|v.*=.{.word=x.word,.cat=t,.score=0};
            slots[i]=list;
        }
        const r=try ccg.compile(b,slots[0..ws.len],true);
        if(r==.derived)return result(a,w[0..ws.len],"Directional CCG typed chart; root S; application/harmonic composition licensed.",tries);
        if(r==.abstain)uncertain=true;
    }
    return .{.state=if(uncertain).abstain else .not_derived,.attempts=tries,.trace="CCG bounded chart found no sentence."};
}
// Formal basis [3]: Derek Proudian and Carl Pollard, "Parsing Head-Driven
// Phrase Structure Grammar," ACL 1985, 167-171, §1.
// Primary paper: https://aclanthology.org/P85-1021/
// A lexical head specifies compatible complements (SUBCAT); features restrict
// which arguments discharge these requirements. Our flat masks implement
// compatibility as nonempty set intersection: compatible(A,B) iff A∩B != ∅.
// In this experiment V selects object before subject for transitive clauses;
// noun phrases check number, person and case where needed. These are
// simplified, local lexical constraints, not full recursive HPSG feature
// structures, binding theory, or a claim of broad English coverage.
// 3. HPSG-inspired flat agreement feature and lexical complement head.
fn hpsgNP(seq:[]const W,require:Tag,cas:Mask)bool{
    if(seq.len==0)return false;
    const head=seq[seq.len-1];
    for(head.tags)|t|{
        if(t.kind!=.noun and t.kind!=.pronoun)continue;
        if((require.num&t.num)==0 or (require.person&t.person)==0)continue;
        if(t.kind==.pronoun){if(seq.len==1 and t.case&cas!=0)return true;continue;}
        if(seq.len<2)continue;
        var det=false;for(seq[0].tags)|d|if(d.kind==.det and d.num&t.num!=0){det=true;break;};
        if(!det)continue;
        var ok=true;
        for(seq[1..seq.len-1])|w|{
            var adj=false;for(w.tags)|j|if(j.kind==.adj and j.num&t.num!=0){adj=true;break;};
            if(!adj){ok=false;break;}
        }
        if(ok)return true;
    }
    return false;
}
fn hpsgClause(seq:[]const W)bool{
    for(seq,0..)|w,i|{
        if(i==0)continue;
        for(w.tags)|head|{
            if(head.kind!=.verb)continue;
            // SUBCAT as a sequence: direct-object complement before subject is discharged.
            if(head.arity==2){
                if(i+1>=seq.len)continue;
                const object=Tag{.kind=.pronoun,.num=6,.person=56,.case=128};
                if(!hpsgNP(seq[i+1..],object,128))continue;
            }else if(i+1!=seq.len)continue;
            if(hpsgNP(seq[0..i],head,64))return true;
        }
    }
    return false;
}
fn hpsgSentence(seq:[]const W)bool{
    for(seq,0..)|w,i|if(has(w,.conj)){return hpsgClause(seq[0..i]) and hpsgClause(seq[i+1..]);};
    return hpsgClause(seq);
}
pub fn hpsg(a:Alloc,ws:[]const W,seed:u64)!Result{
    _=sf; // semantic_features.zig is a separate literal-domain extension, not part of this comparison.
    var p=Perm.init(ws,seed^0x33);var w:[max_words]W=undefined;var tries:usize=0;
    while(p.next(&w)){
        if(tries==512)return .{.state=.abstain,.attempts=tries,.trace="Head-driven search bound."};
        tries+=1;if(hpsgSentence(w[0..ws.len]))return result(a,w[0..ws.len],"Head-driven lexical SUBCAT discharged; NP head number/person/case compatible; coordination uses complete clauses.",tries);
    }
    return .{.state=.not_derived,.attempts=tries,.trace="No licensed head/complement analysis."};
}
// Formal basis [4]: Christy Doran, Dania Egedi, Beth Ann Hockey, B. Srinivas,
// and Martin Zaidel, "XTAG System - A Wide Coverage Grammar for English,"
// COLING 1994, vol. 2, §§1 and 2.3.
// Primary paper: https://aclanthology.org/C94-2149/
// Lexicalized Tree Adjoining Grammar builds structures from anchored
// elementary trees by substitution and adjunction. Substitution replaces a
// designated site by a compatible tree. Adjunction inserts an auxiliary tree
// with matching root and foot around a subtree. Our verb-anchored S/VP tree
// has NP argument sites; adjective N wrapping is the limited adjunction
// analogue. The leaf sequence must consume exactly the original word bag.
// This is independent tree construction, not the XTAG parser or full grammar.
// 4. XTAG-inspired tree substitution + adjective adjunction. Each lexical verb
// anchors an elementary S tree with NP substitution sites. Independent from
// hpsgSentence: construct explicit nodes and verify tree yield.
const Label=enum{S,VP,NP,N,Coord};
const Site=enum{subject,object};
const Node=union(enum){terminal:[]const u8,site:Site,branch:struct{label:Label,children:[]const *const Node}};
fn node(a:Alloc,x:Node)!*const Node{const p=try a.create(Node);p.*=x;return p;}
fn leaf(a:Alloc,w:[]const u8)!*const Node{return node(a,.{.terminal=w});}
fn branch(a:Alloc,l:Label,children:[]const *const Node)!*const Node{return node(a,.{.branch=.{.label=l,.children=try a.dupe(*const Node,children)}});}
fn graft(a:Alloc,t:*const Node,site:Site,np:*const Node)anyerror!*const Node{
    return switch(t.*){
        .terminal=>t,
        .site=>|x|if(x==site)np else t,
        .branch=>|b|blk:{const ch=try a.alloc(*const Node,b.children.len);for(b.children,0..)|v,i|ch[i]=try graft(a,v,site,np);break :blk try branch(a,b.label,ch);},
    };
}
const NP=struct{tree:*const Node,num:Mask,person:Mask,adjunctions:usize};
fn tagNP(a:Alloc,seq:[]const W,case:Mask,desired_num:Mask,desired_person:Mask)!?NP{
    if(seq.len==0)return null;
    for(seq[seq.len-1].tags)|head|{
        if(head.num&desired_num==0 or head.person&desired_person==0)continue;
        if(head.kind==.pronoun and seq.len==1 and head.case&case!=0)
            return .{.tree=try branch(a,.NP,&.{try leaf(a,seq[0].word)}),.num=head.num,.person=head.person,.adjunctions=0};
        if(head.kind!=.noun or seq.len<2)continue;
        var det_ok=false;for(seq[0].tags)|q|if(q.kind==.det and q.num&head.num!=0){det_ok=true;break;};
        if(!det_ok)continue;
        // Lexical noun anchor; each adjective auxiliary N tree adjoins at N foot.
        var n=try branch(a,.N,&.{try leaf(a,seq[seq.len-1].word)});
        var i=seq.len-1;var adj:usize=0;var good=true;
        while(i>1){i-=1;var allowed=false;for(seq[i].tags)|x|if(x.kind==.adj and x.num&head.num!=0){allowed=true;break;};
            if(!allowed){good=false;break;}
            n=try branch(a,.N,&.{try leaf(a,seq[i].word),n});adj+=1;
        }
        if(!good)continue;
        return .{.tree=try branch(a,.NP,&.{try leaf(a,seq[0].word),n}),.num=head.num,.person=head.person,.adjunctions=adj};
    }
    return null;
}
const TreeResult=struct{tree:*const Node,substitutions:usize,adjunctions:usize};
fn tagClause(a:Alloc,seq:[]const W)!?TreeResult{
    for(seq,0..)|w,i|{
        if(i==0)continue;
        for(w.tags)|v|{
            if(v.kind!=.verb)continue;
            const subject=try tagNP(a,seq[0..i],64,v.num,v.person) orelse continue;
            const vword=try leaf(a,w.word);
            const subject_site=try node(a,.{.site=.subject});
            if(v.arity==1 and i+1==seq.len){
                const elementary=try branch(a,.S,&.{subject_site,try branch(a,.VP,&.{vword})});
                return .{.tree=try graft(a,elementary,.subject,subject.tree),.substitutions=1,.adjunctions=subject.adjunctions};
            }
            if(v.arity==2 and i+1<seq.len){
                const obj=try tagNP(a,seq[i+1..],128,6,56) orelse continue;
                const elementary=try branch(a,.S,&.{subject_site,try branch(a,.VP,&.{vword,try node(a,.{.site=.object})})});
                const withsubject=try graft(a,elementary,.subject,subject.tree);
                return .{.tree=try graft(a,withsubject,.object,obj.tree),.substitutions=2,.adjunctions=subject.adjunctions+obj.adjunctions};
            }
        }
    }
    return null;
}
fn tagSentence(a:Alloc,seq:[]const W)!?TreeResult{
    for(seq,0..)|w,i|if(has(w,.conj)){
        const l=try tagClause(a,seq[0..i]) orelse return null;const r=try tagClause(a,seq[i+1..]) orelse return null;
        return .{.tree=try branch(a,.Coord,&.{l.tree,try leaf(a,w.word),r.tree}),.substitutions=l.substitutions+r.substitutions+2,.adjunctions=l.adjunctions+r.adjunctions};
    };
    return tagClause(a,seq);
}
fn yieldCheck(t:*const Node,seq:[]const W,i:*usize)bool{
    switch(t.*){
        .terminal=>|w|{if(i.*>=seq.len or !std.mem.eql(u8,w,seq[i.*].word))return false;i.*+=1;return true;},
        .site=>return false,
        .branch=>|b|{for(b.children)|x|if(!yieldCheck(x,seq,i))return false;return true;},
    }
}
// Direct TAG generation: select an anchored elementary verb tree and partition
// occurrence IDs into NP substitutions; adjoin adjective auxiliary N trees.
// This avoids factorial whole-sentence permutation search and keeps exact yield.
fn tagBagNP(a:Alloc,bag:[]const W,case:Mask,desired_num:Mask,desired_person:Mask)!?NP{
    if(bag.len==0)return null;
    for(bag,0..)|w,hi|for(w.tags)|head|{
        if(head.num&desired_num==0 or head.person&desired_person==0)continue;
        if(head.kind==.pronoun and bag.len==1 and head.case&case!=0)
            return .{.tree=try branch(a,.NP,&.{try leaf(a,w.word)}),.num=head.num,.person=head.person,.adjunctions=0};
        if(head.kind!=.noun or bag.len<2)continue;
        for(bag,0..)|det,di|{
            if(di==hi)continue;
            var compatible=false;for(det.tags)|d|if(d.kind==.det and d.num&head.num!=0){compatible=true;break;};
            if(!compatible)continue;
            var n=try branch(a,.N,&.{try leaf(a,w.word)});
            var adj:usize=0;var ok=true;
            var j=bag.len;
            while(j>0){j-=1;if(j==hi or j==di)continue;
                var adj_ok=false;for(bag[j].tags)|t|if(t.kind==.adj and t.num&head.num!=0){adj_ok=true;break;};
                if(!adj_ok){ok=false;break;}
                n=try branch(a,.N,&.{try leaf(a,bag[j].word),n});adj+=1;
            }
            if(ok)return .{.tree=try branch(a,.NP,&.{try leaf(a,det.word),n}),.num=head.num,.person=head.person,.adjunctions=adj};
        }
    };
    return null;
}
fn splitBag(bag:[]const W,skip:usize,set:u16,lo:*[max_words]W,hi:*[max_words]W)struct{n:usize,m:usize}{
    var n:usize=0;var m:usize=0;
    for(bag,0..)|w,i|{
        if(i==skip)continue;
        if(set&mask(i)!=0){lo[n]=w;n+=1;}else{hi[m]=w;m+=1;}
    }
    return .{.n=n,.m=m};
}
fn tagBagClause(a:Alloc,bag:[]const W)!?TreeResult{
    if(bag.len<2)return null;
    for(bag,0..)|w,vi|for(w.tags)|v|{
        if(v.kind!=.verb)continue;
        // Every partition of available occurrences into left and right NP
        // substitution sites; no sentence template ranking or word deletion.
        const total=mask(bag.len);
        for(1..total)|set0|{
            const set:u16=@intCast(set0);
            if(set&mask(vi)!=0)continue;
            var lo:[max_words]W=undefined;var hi:[max_words]W=undefined;
            const sizes=splitBag(bag,vi,set,&lo,&hi);
            if(v.arity==1 and sizes.m!=0)continue;
            if(v.arity==2 and sizes.m==0)continue;
            const sub=try tagBagNP(a,lo[0..sizes.n],64,v.num,v.person) orelse continue;
            const vword=try leaf(a,w.word);
            const site=try node(a,.{.site=.subject});
            if(v.arity==1){
                const tree=try branch(a,.S,&.{site,try branch(a,.VP,&.{vword})});
                return .{.tree=try graft(a,tree,.subject,sub.tree),.substitutions=1,.adjunctions=sub.adjunctions};
            }
            if(v.arity==2){
                const obj=try tagBagNP(a,hi[0..sizes.m],128,6,56) orelse continue;
                const tree=try branch(a,.S,&.{site,try branch(a,.VP,&.{vword,try node(a,.{.site=.object})})});
                return .{.tree=try graft(a,try graft(a,tree,.subject,sub.tree),.object,obj.tree),.substitutions=2,.adjunctions=sub.adjunctions+obj.adjunctions};
            }
        }
    };
    return null;
}
fn tagBagSentence(a:Alloc,bag:[]const W)!?TreeResult{
    for(bag,0..)|w,i|if(has(w,.conj)){
        const total=mask(bag.len);
        for(1..total)|set0|{
            const set:u16=@intCast(set0);if(set&mask(i)!=0)continue;
            var lo:[max_words]W=undefined;var hi:[max_words]W=undefined;
            const sizes=splitBag(bag,i,set,&lo,&hi);
            const l=try tagBagClause(a,lo[0..sizes.n]) orelse continue;
            const r=try tagBagClause(a,hi[0..sizes.m]) orelse continue;
            return .{.tree=try branch(a,.Coord,&.{l.tree,try leaf(a,w.word),r.tree}),.substitutions=l.substitutions+r.substitutions+2,.adjunctions=l.adjunctions+r.adjunctions};
        }
        return null;
    };
    return tagBagClause(a,bag);
}
fn takeYield(t:*const Node,bag:[]const W,used:*u16,out:*[max_words]W,i:*usize)bool{
    switch(t.*){
        .terminal=>|w|{
            for(bag,0..)|v,j|if(used.*&mask(j)==0 and std.mem.eql(u8,v.word,w)){used.*|=mask(j);out[i.*]=v;i.*+=1;return true;};
            return false;
        },
        .site=>return false,
        .branch=>|b|{for(b.children)|v|if(!takeYield(v,bag,used,out,i))return false;return true;},
    }
}
pub fn xtag(a:Alloc,ws:[]const W,seed:u64)!Result{
    var arena=std.heap.ArenaAllocator.init(a);defer arena.deinit();const b=arena.allocator();
    var bag:[max_words]W=undefined;@memcpy(bag[0..ws.len],ws);var rng=std.Random.DefaultPrng.init(seed^0x44);rng.random().shuffle(W,bag[0..ws.len]);
    const r=try tagBagSentence(b,bag[0..ws.len]) orelse return .{.state=.not_derived,.attempts=1,.trace="No anchored substitution/adjunction structure consumes the bag."};
    var out:[max_words]W=undefined;var used:u16=0;var i:usize=0;
    if(!takeYield(r.tree,bag[0..ws.len],&used,&out,&i) or i!=ws.len)return error.TreeYieldMismatch;
    const t=try std.fmt.allocPrint(b,"Direct verb-anchored elementary tree; {d} substitutions and {d} adjective auxiliary adjunctions; exact occurrence yield checked.",.{r.substitutions,r.adjunctions});
    return result(a,out[0..i],t,1);
}
// Design basis [5]: Albert Gatt and Ehud Reiter, "SimpleNLG: A Realisation
// Engine for Practical Applications," ENLG 2009, 90-93, §1.
// Primary paper: https://aclanthology.org/W09-0613/
// The paper separates tactical linguistic decisions from surface realization.
// Our algorithm selects a compatible subject/object/determiner/modifier
// phrase specification, then deterministically linearizes it into an ordered
// sequence. Existing word forms are preserved; this does NOT implement
// SimpleNLG's complete morphology, syntax or realization library.
// This is an engineering design approach, not a mathematical theorem.
// 5. SimpleNLG-inspired realization from explicit chosen phrase roles.
// No order-permutation parsing: choose compatible lexical heads from bag,
// assign unused determiners/adjectives, build typed phrase spec and linearize.
const NPPlan=struct{det:?usize=null,head:usize,mods:[max_words]usize=undefined,nmods:usize=0,tag:Tag};
fn mask(i:usize)u16{return @as(u16,1)<<@as(u4,@intCast(i));}
fn findDet(bag:[]const W,used:u16,num:Mask)?usize{
    for(bag,0..)|w,i|if(used&mask(i)==0){for(w.tags)|t|if(t.kind==.det and t.num&num!=0)return i;};
    return null;
}
fn planNP(bag:[]const W,i:usize,t:Tag,used:u16,cas:Mask)?NPPlan{
    if(t.kind==.pronoun){if(t.case&cas==0)return null;return .{.head=i,.tag=t};}
    if(t.kind!=.noun)return null;
    const det=findDet(bag,used|mask(i),t.num) orelse return null;
    return .{.head=i,.det=det,.tag=t};
}
fn addNP(bag:[]const W,p:NPPlan,dest:*[max_words]W,i:*usize)void{
    if(p.det)|d|{dest[i.*]=bag[d];i.*+=1;}
    for(p.mods[0..p.nmods])|m|{dest[i.*]=bag[m];i.*+=1;}
    dest[i.*]=bag[p.head];i.*+=1;
}
fn simpleClause(bag:[]const W,dest:*[max_words]W)!bool{
    const all=(mask(bag.len)-1);
    for(bag,0..)|w,vi|for(w.tags)|v|{
        if(v.kind!=.verb)continue;
        for(bag,0..)|sw,si|{
            if(si==vi)continue;
            for(sw.tags)|st|{
                if(st.num&v.num==0 or st.person&v.person==0)continue;
                const sp0=planNP(bag,si,st,mask(vi),64) orelse continue;
                var s_used=mask(vi)|mask(si);if(sp0.det)|d|s_used|=mask(d);
                // Object optional in the selected valency frame, not a grammar guess.
                for(0..bag.len+1)|oi|{
                    if(v.arity==1 and oi!=bag.len)continue;
                    if(v.arity==2 and (oi==bag.len or s_used&mask(oi)!=0))continue;
                    const tags=if(oi==bag.len) &[_]Tag{.{.kind=.noun}} else bag[oi].tags;
                    for(tags)|ot|{
                        var sp=sp0;var op:?NPPlan=null;var used=s_used;
                        if(oi<bag.len){
                            op=planNP(bag,oi,ot,used,128) orelse continue;used|=mask(oi);if(op.?.det)|d|used|=mask(d);
                        }
                        var ok=true;
                        for(bag,0..)|word,j|{
                            if(used&mask(j)!=0)continue;
                            var placed=false;
                            for(word.tags)|m|{
                                if(m.kind!=.adj)continue;
                                // Tactical choice is input order: prefer subject noun, else object noun.
                                if(sp.det!=null and m.num&sp.tag.num!=0){sp.mods[sp.nmods]=j;sp.nmods+=1;placed=true;break;}
                                if(op!=null and op.?.det!=null and m.num&op.?.tag.num!=0){op.?.mods[op.?.nmods]=j;op.?.nmods+=1;placed=true;break;}
                            }
                            if(!placed){ok=false;break;}used|=mask(j);
                        }
                        if(!ok or used!=all)continue;
                        var n:usize=0;addNP(bag,sp,dest,&n);dest[n]=bag[vi];n+=1;
                        if(op)|x|addNP(bag,x,dest,&n);
                        if(n!=bag.len)return error.LinearizationMismatch;
                        return true;
                    }
                }
            }
        }
    };
    return false;
}
pub fn realization(a:Alloc,ws:[]const W,seed:u64)!Result{
    var bag:[max_words]W=undefined;@memcpy(bag[0..ws.len],ws);var rng=std.Random.DefaultPrng.init(seed^0x55);
    // If input includes a conjunction, its input position partitions two tactical
    // clause bags; shuffle within each independently and linearize their plans.
    for(bag[0..ws.len],0..)|w,i|if(has(w,.conj)){
        if(i==0 or i+1==ws.len)return .{.state=.abstain,.trace="Coordinate input needs two clause bags."};
        rng.random().shuffle(W,bag[0..i]);rng.random().shuffle(W,bag[i+1..ws.len]);
        var left:[max_words]W=undefined;var right:[max_words]W=undefined;
        if(!try simpleClause(bag[0..i],&left) or !try simpleClause(bag[i+1..ws.len],&right))return .{.state=.abstain,.trace="Cannot realize one supplied conjunct."};
        @memcpy(bag[0..i],left[0..i]);@memcpy(bag[i+1..ws.len],right[0..ws.len-i-1]);
        return result(a,bag[0..ws.len],"Tactical clause partitions -> NP/VP feature plans -> coordinated surface realization.",1);
    };
    rng.random().shuffle(W,bag[0..ws.len]);
    var dest:[max_words]W=undefined;
    if(!try simpleClause(bag[0..ws.len],&dest))return .{.state=.abstain,.trace="No complete tactical role assignment in fragment."};
    return result(a,dest[0..ws.len],"Lexical role selection -> NP/VP phrase specifications -> linearize existing surface forms. Input inflections preserved.",1);
}
fn render(w:*std.Io.Writer,r:Result)!void{
    if(r.state==.derived){
        for(r.words[0..r.n],0..)|word,i|{
            if(i!=0)try w.writeByte(' ');
            if(i==0 or std.mem.eql(u8,word,"i") or std.mem.eql(u8,word,"mara") or std.mem.eql(u8,word,"elin") or std.mem.eql(u8,word,"tern")){
                try w.writeByte(std.ascii.toUpper(word[0]));try w.writeAll(word[1..]);
            }else try w.writeAll(word);
        }
        try w.writeAll(". ");
    }else try w.print("[{s}] ",.{@tagName(r.state)});
    try w.print("\n  {s} (search attempts: {d})\n",.{r.trace,r.attempts});
}
// Experiment harness (Bard-original): all five methods consume an identical
// lexical occurrence multiset. Seeded diversity and confidence frequencies
// are empirical observations, not probabilities of semantic correctness.
// Sn/Mnx/Fr are evaluated in the separate labeled_formalisms.zig contract.
pub fn main(init:std.process.Init)!void{
    const a=init.arena.allocator();const args=try init.minimal.args.toSlice(a);
    var seed:u64=1958;var offset:usize=1;var as_json=false;
    while(offset<args.len){
        if(std.mem.eql(u8,args[offset],"--seed")){if(offset+1>=args.len)return error.ExpectedSeed;seed=try std.fmt.parseInt(u64,args[offset+1],10);offset+=2;continue;}
        if(std.mem.eql(u8,args[offset],"--json")){as_json=true;offset+=1;continue;}
        break;
    }
    const default=[_] []const u8{"the","old","knight","carries","the","lantern"};
    const bag:[]const []const u8=if(args.len>offset)args[offset..] else &default;
    const lex=try ccg.loadLexicon(a);
    const ws=try lookup(a,lex,bag) orelse return error.UnknownWordOrLength;
    var buf:[4096]u8=undefined;var wr=std.Io.File.stdout().writer(init.io,&buf);const out=&wr.interface;
    if(!as_json){
        try out.print("Five independent restricted formalism experiments; seed={d}; identical input words:",.{seed});
        for(ws)|w|try out.print(" {s}",.{w.word});
        try out.writeAll("\n\n");
    }
    const methods=[_]struct{label:[]const u8,run:*const fn(Alloc,[]const W,u64)anyerror!Result}{
        .{.label="Lambek (1958)",.run=lambek},.{.label="CCG",.run=categorial},.{.label="HPSG-inspired",.run=hpsg},.{.label="XTAG-inspired",.run=xtag},.{.label="SimpleNLG-style realization",.run=realization},
    };
    const JsonRecord=struct{method:[]const u8,state:[]const u8,words:[]const []const u8,trace:[]const u8,attempts:usize};
    var records:std.ArrayList(JsonRecord)=.empty;
    for(methods)|method|{
        var arena=std.heap.ArenaAllocator.init(init.gpa);defer arena.deinit();
        const r=try method.run(arena.allocator(),ws,seed);
        if(r.state==.derived and !sameBag(r,bag))return error.WordMultisetMismatch;
        if(as_json){try records.append(a,.{.method=method.label,.state=@tagName(r.state),.words=try a.dupe([]const u8,r.words[0..r.n]),.trace=try a.dupe(u8,r.trace),.attempts=r.attempts});}
        else{try out.print("{s}: ",.{method.label});try render(out,r);try out.flush();}
    }
    if(as_json){try std.json.Stringify.value(.{.seed=seed,.input=bag,.scope="Five restricted independent experiments; identical lexical occurrence multiset; no LLM.",.results=records.items},.{.whitespace=.indent_2},out);try out.writeByte('\n');try out.flush();}
}
fn sameBag(r:Result,bag:[]const []const u8)bool{
    if(r.state!=.derived or r.n!=bag.len)return false;
    var used:[max_words]bool=@splat(false);
    for(r.words[0..r.n])|w|{
        var ok=false;for(bag,0..)|x,i|if(!used[i] and std.ascii.eqlIgnoreCase(w,x)){used[i]=true;ok=true;break;};
        if(!ok)return false;
    }
    return true;
}
test "five independent formalisms preserve occurrence multiset"{
    var arena=std.heap.ArenaAllocator.init(std.testing.allocator);defer arena.deinit();const a=arena.allocator();
    const lex=try ccg.loadLexicon(a);
    const input=[_] []const u8{"the","knight","carries","the","lantern"};
    const ws=(try lookup(a,lex,&input)).?;
    for([_]*const fn(Alloc,[]const W,u64)anyerror!Result{lambek,categorial,hpsg,xtag,realization})|f|{
        const r=try f(a,ws,1958);
        try std.testing.expect(sameBag(r,&input));
        try std.testing.expect(r.trace.len>0);
    }
}

test "compound, impossible agreement and longer XTAG attachment"{
    var arena=std.heap.ArenaAllocator.init(std.testing.allocator);defer arena.deinit();const a=arena.allocator();
    const lex=try ccg.loadLexicon(a);const funcs=[_]*const fn(Alloc,[]const W,u64)anyerror!Result{lambek,categorial,hpsg,xtag,realization};
    const compound=[_] []const u8{"he","waits","and","she","smiles"};const c=(try lookup(a,lex,&compound)).?;
    for(funcs)|f|try std.testing.expect(sameBag(try f(a,c,1958),&compound));
    const impossible=[_] []const u8{"the","wolves","runs"};const bad=(try lookup(a,lex,&impossible)).?;
    for(funcs)|f|try std.testing.expect((try f(a,bad,1958)).state!=.derived);
    const long=[_] []const u8{"the","old","quiet","knight","carries","the","lantern"};const l=(try lookup(a,lex,&long)).?;
    try std.testing.expect(sameBag(try xtag(a,l,1958),&long));
}

// Label-directed ordered proof entry points. The caller supplies a proposed
// word ordering from the same multiset that satisfies the application's
// Sn/Mnx/Fr binding. Those labels are a search constraint, not a grammar rule.
// The five methods still prove/realize each proposal independently.

// [1] Lambek (1958), §8: cut-free ordered sequent on ground feature atoms.
// Signed-balance is a necessary negative filter only. See citation above.
pub fn lambekOrdered(a:Alloc,ws:[]const W)!Result{
    var arena=std.heap.ArenaAllocator.init(a);defer arena.deinit();const b=arena.allocator();
    const goal=try lam.at(b,"S:0:0:0:8");var options:[max_words][]const *const lam.Type=undefined;
    for(ws,0..)|w,i|options[i]=try grounded(b,w);
    var seq:[max_words]*const lam.Type=undefined;var fuel:usize=4096;var scan:usize=200000;var uncertain=false;
    if(try lamTry(b,options[0..ws.len],&seq,0,goal,&fuel,&scan,&uncertain))|steps|{
        const t=try std.fmt.allocPrint(b,"Directed order; independent grounded cut-free Lambek proof; {d} proof nodes.",.{steps});
        return result(a,ws,t,1);
    }
    return .{.state=if(uncertain).abstain else .not_derived,.attempts=1,.trace="No bounded ground sequent for directed order."};
}
// [2] Baldridge/Kruijff (2003) §2, independent CCG chart.
pub fn categorialOrdered(a:Alloc,ws:[]const W)!Result{
    var arena=std.heap.ArenaAllocator.init(a);defer arena.deinit();const b=arena.allocator();
    var slots:[max_words][]const ccg.Choice=undefined;
    for(ws,0..)|x,i|{
        const list=try b.alloc(ccg.Choice,x.types.len);
        for(list,x.types)|*v,t|v.*=.{.word=x.word,.cat=t,.score=0};
        slots[i]=list;
    }
    const r=try ccg.compile(b,slots[0..ws.len],true);
    if(r==.derived)return result(a,ws,"Directed order; independent CCG chart root S, directional application/composition.",1);
    return .{.state=if(r==.abstain).abstain else .not_derived,.attempts=1,.trace="No bounded CCG chart root."};
}
// [3] Proudian/Pollard (1985) §1: lexical head and SUBCAT constraints.
pub fn hpsgOrdered(a:Alloc,ws:[]const W)!Result{
    if(hpsgSentence(ws))return result(a,ws,"Directed order; independent lexical SUBCAT discharge and feature compatibility.",1);
    return .{.state=.not_derived,.attempts=1,.trace="Head/complement requirements not satisfied."};
}
// [4] Doran et al. (1994) §§1/2.3: anchored elementary trees,
// substitution and adjective adjunction; reconstruct and verify exact yield.
pub fn xtagOrdered(a:Alloc,ws:[]const W)!Result{
    var arena=std.heap.ArenaAllocator.init(a);defer arena.deinit();const b=arena.allocator();
    const tree=try tagSentence(b,ws) orelse return .{.state=.not_derived,.attempts=1,.trace="No anchored tree at directed order."};
    var i:usize=0;
    if(!yieldCheck(tree.tree,ws,&i) or i!=ws.len)return error.TreeYieldMismatch;
    const trace=try std.fmt.allocPrint(b,"Directed order; independently grafted TAG tree; {d} substitutions, {d} adjective adjunctions, exact yield.",.{tree.substitutions,tree.adjunctions});
    return result(a,ws,trace,1);
}
// [5] Gatt/Reiter (2009) §1: separate tactical phrase plan from surface
// realization. The supplied role-compatible order indicates which words
// belong in each NP. Construct NP specifications independently; linearize
// and compare the exact occurrence yield. Not a parser copied from HPSG.
fn directedNP(bag:[]const W,lo:usize,hi:usize,num:Mask,person:Mask,cas:Mask)?NPPlan{
    if(lo>=hi)return null;const head=hi-1;
    for(bag[head].tags)|t|{
        if(t.num&num==0 or t.person&person==0)continue;
        if(t.kind==.pronoun and lo==head and t.case&cas!=0)return .{.head=head,.tag=t};
        if(t.kind!=.noun or lo==head)continue;
        var det=false;for(bag[lo].tags)|d|{if(d.kind==.det and d.num&t.num!=0){det=true;break;}}
        if(!det)continue;
        var plan=NPPlan{.head=head,.det=lo,.tag=t};
        var ok=true;for(lo+1..head)|i|{
            var valid=false;for(bag[i].tags)|m|{if(m.kind==.adj and m.num&t.num!=0){valid=true;break;}}
            if(!valid){ok=false;break;}plan.mods[plan.nmods]=i;plan.nmods+=1;
        }
        if(ok)return plan;
    }
    return null;
}
pub fn realizationOrdered(a:Alloc,ws:[]const W)!Result{
    // Only the single-clause contract (not the unlabelled compound baseline).
    for(ws,0..)|word,vi|{
        if(vi==0)continue;
        for(word.tags)|v|{
            if(v.kind!=.verb)continue;
            if(v.arity==1 and vi+1!=ws.len)continue;
            if(v.arity==2 and vi+1>=ws.len)continue;
            const sp=directedNP(ws,0,vi,v.num,v.person,64) orelse continue;
            const op=if(v.arity==2)directedNP(ws,vi+1,ws.len,6,56,128) orelse continue else null;
            var dest:[max_words]W=undefined;var n:usize=0;
            addNP(ws,sp,&dest,&n);dest[n]=word;n+=1;if(op)|x|addNP(ws,x,&dest,&n);
            if(n!=ws.len)return error.LinearizationMismatch;
            for(dest[0..n],ws)|d,w|{if(!std.mem.eql(u8,d.word,w.word))return error.LinearizationMismatch;}
            return result(a,dest[0..n],"Directed phrase specifications; independent SimpleNLG-style feature planning and exact surface realization.",1);
        }
    }
    return .{.state=.not_derived,.attempts=1,.trace="No compatible complete directed phrase plan."};
}

// New action-modifier fragment, December 24 2026. A manner adjunct is a
// genuine VP modifier, not a free token. Allowed orders: NP ADV* V (NP)
// ADV*. No medial adverb between transitive verb/object, scope over entire
// sentences, negation, or arbitrary multi-clause attachment in this pilot.
// [1]/[2] Lambek and CCG use the complete ordered VP/VP or VP\VP lexical
// type directly; existing lambekOrdered/categorialOrdered prove every word.
// For [3]–[5] the lexical adjunct boundary is shared, but each independently
// verifies/builds/realizes the core and attaches every adjunct in the VP.
const ActionParts=struct{
    core:[max_words]W=undefined,n:usize=0,vi:usize,pre_lo:usize,post_lo:usize,
};
fn parts(ws:[]const W,vi:usize)?ActionParts{
    if(vi==0 or !has(ws[vi],.verb))return null;
    var pre=vi;while(pre>0 and has(ws[pre-1],.adv_pre))pre-=1;
    var post=ws.len;while(post>vi+1 and has(ws[post-1],.adv_post))post-=1;
    if(pre==0)return null;
    var r=ActionParts{.vi=vi,.pre_lo=pre,.post_lo=post};
    for(ws,0..)|w,i|{
        if((i>=pre and i<vi) or i>=post)continue;
        if(has(w,.adv_pre) or has(w,.adv_post))return null; // stray or medial adjunct
        r.core[r.n]=w;r.n+=1;
    }
    return r;
}
pub fn hpsgActionOrdered(a:Alloc,ws:[]const W)!Result{
    // [3] Proudian & Pollard (1985) §1: head and complement features.
    // Our restricted lexical MOD constraint adds a manner adjunct to an
    // otherwise independently saturated finite VP; it does not fill SUBCAT.
    for(ws,0..)|_,vi|{
        const p=parts(ws,vi) orelse continue;
        if(hpsgClause(p.core[0..p.n]))return result(a,ws,"HPSG-inspired: independent head SUBCAT discharge; lexical VP adjuncts licensed, no adjunct consumes a complement.",1);
    }
    return .{.state=.not_derived,.attempts=1,.trace="Action head/adjunct requirements not satisfied."};
}
pub fn xtagActionOrdered(a:Alloc,ws:[]const W)!Result{
    // [4] Doran et al. (1994) §§1/2.3: anchored S/VP tree grafting.
    // Adverbs use an explicit VP root/foot wrapping operation around the
    // verb-anchored VP after its NP substitution sites are filled.
    var arena=std.heap.ArenaAllocator.init(a);defer arena.deinit();const b=arena.allocator();
    for(ws,0..)|_,vi|{
        const p=parts(ws,vi) orelse continue;
        const t=try tagClause(b,p.core[0..p.n]) orelse continue;
        if(t.tree.*!=.branch or t.tree.branch.label!=.S or t.tree.branch.children.len!=2)continue;
        const ch=t.tree.branch.children;var vp=ch[1];
        if(vp.*!=.branch or vp.branch.label!=.VP)continue;
        var i=vi;var adjs:usize=0;
        while(i>p.pre_lo){i-=1;vp=try branch(b,.VP,&.{try leaf(b,ws[i].word),vp});adjs+=1;}
        for(ws[p.post_lo..])|w|{vp=try branch(b,.VP,&.{vp,try leaf(b,w.word)});adjs+=1;}
        const root=try branch(b,.S,&.{ch[0],vp});var index:usize=0;
        if(!yieldCheck(root,ws,&index) or index!=ws.len)return error.TreeYieldMismatch;
        const tr=try std.fmt.allocPrint(b,"XTAG-inspired: {d} substitutions, {d} noun and {d} VP adjunct tree operations; full yield checked.",.{t.substitutions,t.adjunctions,adjs});
        return result(a,ws,tr,1);
    }
    return .{.state=.not_derived,.attempts=1,.trace="No anchored VP adjunct tree for directed order."};
}
pub fn realizationActionOrdered(a:Alloc,ws:[]const W)!Result{
    // [5] Gatt/Reiter (2009) §1: tactical phrase plan vs realization.
    // The independent clause plan is realized, then the VP plan places
    // pre-/post-adverbs in their licensed linear slots; exact yield checked.
    for(ws,0..)|_,vi|{
        const p=parts(ws,vi) orelse continue;
        const r=try realizationOrdered(a,p.core[0..p.n]);if(r.state!=.derived)continue;
        var dest:[max_words]W=undefined;var n:usize=0;
        // Core subject occupies pre_lo words; core verb + object follow.
        for(p.core[0..p.pre_lo])|w|{dest[n]=w;n+=1;}
        for(ws[p.pre_lo..vi])|w|{dest[n]=w;n+=1;}
        for(p.core[p.pre_lo..p.n])|w|{dest[n]=w;n+=1;}
        for(ws[p.post_lo..])|w|{dest[n]=w;n+=1;}
        if(n!=ws.len)return error.LinearizationMismatch;
        for(dest[0..n],ws)|d,w|{if(!std.mem.eql(u8,d.word,w.word))return error.LinearizationMismatch;}
        return result(a,dest[0..n],"SimpleNLG-style: independent core phrase plan with explicit pre/post VP adverb realization; full yield checked.",1);
    }
    return .{.state=.not_derived,.attempts=1,.trace="No complete licensed action phrase plan."};
}
