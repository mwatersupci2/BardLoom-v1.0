// Shared semantic input contract, deliberately outside the five grammar proofs.
// Only active voice, one predicate, distinct surface entity names in this pilot.
// Sn is a context entity registry, not a claim that all entities are grammatical subjects.
// Original Bard extension proposed by Michael Waters, Dec 24, 2026.
// Sn = {S1,...,Sn}, stable contextual referent IDs.
// F(Sa,Sb) = ordered actor/object binding; M[n]x = modifier n attached
// to contextual referent x. Fr(F(Sa,Sb)) = F(Sb,Sa) when Fr=true.
// Modifier attachment remains invariant under Fr. This is an application
// contract, NOT an axiom/theorem of Lambek, CCG, HPSG, XTAG or SimpleNLG.
// See five_formalisms.zig [1]-[5] for cited grammar foundations.
// check() verifies the initial one-clause surface roles independently;
// it is not a grammar proof or a game-world feasibility check.
const std=@import("std");
const five=@import("five_formalisms.zig");
const ccg=@import("compiler.zig");
const Entity=struct{id:u16,word:[]const u8};
const Modifier=struct{id:u16,word:[]const u8,x:u16}; // M[n]x -> S id.
const Function=struct{word:[]const u8,actor:u16,object:?u16=null};
pub const Labels=struct{Sn:[]const Entity,F:Function,Mn:[]const Modifier=&.{},Fr:bool=false};
pub const Verdict=enum{match,wrong_roles,wrong_modifier,unsupported_structure,no_derivation};
fn eq(a:[]const u8,b:[]const u8)bool{return std.ascii.eqlIgnoreCase(a,b);}
fn entity(l:Labels,id:u16)?[]const u8{for(l.Sn)|e|if(e.id==id)return e.word;return null;}
fn locate(words:[]const []const u8,w:[]const u8)?usize{
    var pos:?usize=null;
    for(words,0..)|x,i|if(eq(x,w)){if(pos!=null)return null;pos=i;};
    return pos;
}
pub fn validateLabels(l:Labels,bag:[]const []const u8)!void{
    if(l.Sn.len==0 or l.F.word.len==0)return error.EmptyLabels;
    for(l.Sn,0..)|e,i|{
        if(e.id==0 or e.word.len==0)return error.InvalidEntity;
        for(l.Sn[0..i])|p|if(e.id==p.id or eq(e.word,p.word))return error.AmbiguousEntity;
    }
    const actor=entity(l,l.F.actor) orelse return error.UnknownActor;
    if(locate(bag,actor)==null or locate(bag,l.F.word)==null)return error.UnboundPredicateOrActor;
    if(l.F.object)|o|{
        const ob=entity(l,o) orelse return error.UnknownObject;
        if(o==l.F.actor or locate(bag,ob)==null)return error.AmbiguousObject;
    }else if(l.Fr)return error.ReversalNeedsObject;
    for(l.Mn,0..)|m,i|{
        if(m.id==0 or m.word.len==0 or locate(bag,m.word)==null)return error.InvalidModifier;
        if(m.x!=l.F.actor and m.x!=l.F.object)return error.ModifierTargetNotActive;
        for(l.Mn[0..i])|p|if(p.id==m.id or eq(p.word,m.word))return error.AmbiguousModifier;
    }
    // Context-only entities may be registered but cannot silently enter this clause.
    for(l.Sn)|e|if(e.id!=l.F.actor and e.id!=l.F.object and locate(bag,e.word)!=null)return error.ContextEntityInSingleClause;
}
pub fn check(l:Labels,words:[]const []const u8)Verdict{
    const vi=locate(words,l.F.word) orelse return .unsupported_structure;
    const actor=locate(words,entity(l,l.F.actor) orelse return .unsupported_structure) orelse return .unsupported_structure;
    const ob=if(l.F.object)|id|locate(words,entity(l,id) orelse return .unsupported_structure) orelse return .unsupported_structure else null;
    const s=if(l.Fr) ob orelse return .unsupported_structure else actor;
    const o=if(l.Fr) @as(?usize,actor) else ob;
    // This exact fragment is NP + finite lexical verb + optional NP; not passive voice.
    if(s>=vi or (o!=null and o.?<=vi))return .wrong_roles;
    if(s+1!=vi or (o!=null and o.?+1!=words.len) or (o==null and vi+1!=words.len))return .unsupported_structure;
    for(l.Mn)|m|{
        const mi=locate(words,m.word) orelse return .unsupported_structure;
        const head=locate(words,entity(l,m.x) orelse return .unsupported_structure) orelse return .unsupported_structure;
        if(mi>=head or ((mi<vi)!=(head<vi)))return .wrong_modifier;
    }
    return .match;
}
const Rec=struct{method:[]const u8,state:[]const u8,words:[]const []const u8,verdict:Verdict,trace:[]const u8,attempts:usize};
pub fn main(init:std.process.Init)!void{
    const a=init.arena.allocator();const args=try init.minimal.args.toSlice(a);
    var seed:u64=1958;var i:usize=1;var labels:?Labels=null;
    while(i<args.len){
        if(eq(args[i],"--seed")){if(i+1>=args.len)return error.MissingSeed;seed=try std.fmt.parseInt(u64,args[i+1],10);i+=2;continue;}
        if(eq(args[i],"--labels")){if(i+1>=args.len)return error.MissingLabels;const p=try std.json.parseFromSlice(Labels,a,args[i+1],.{});labels=p.value;i+=2;continue;}
        break;
    }
    const l=labels orelse return error.MissingLabels;
    const bag=args[i..];try validateLabels(l,bag);
    const lex=try ccg.loadLexicon(a);const ws=try five.lookup(a,lex,bag) orelse return error.UnknownWordOrLength;
    const methods=[_]struct{label:[]const u8,run:*const fn(std.mem.Allocator,[]const five.W,u64)anyerror!five.Result}{
        .{.label="Lambek (1958)",.run=five.lambek},.{.label="CCG",.run=five.categorial},.{.label="HPSG-inspired",.run=five.hpsg},.{.label="XTAG-inspired",.run=five.xtag},.{.label="SimpleNLG-style realization",.run=five.realization},
    };
    var records:std.ArrayList(Rec)=.empty;var accepted:usize=0;
    for(methods)|method|{
        var arena=std.heap.ArenaAllocator.init(init.gpa);defer arena.deinit();
        const r=try method.run(arena.allocator(),ws,seed);
        const v=if(r.state==.derived)check(l,r.words[0..r.n]) else .no_derivation;
        if(v==.match)accepted+=1;
        try records.append(a,.{.method=method.label,.state=@tagName(r.state),.words=try a.dupe([]const u8,r.words[0..r.n]),.verdict=v,.trace=try a.dupe(u8,r.trace),.attempts=r.attempts});
    }
    var buf:[4096]u8=undefined;var wr=std.Io.File.stdout().writer(init.io,&buf);const out=&wr.interface;
    try std.json.Stringify.value(.{.seed=seed,.input=bag,.labels=l,.matches=accepted,.denominator=methods.len,.scope="One active clause; unchanged independent grammar candidates, explicit label-gate verdicts; not world-validity probabilities.",.results=records.items},.{.whitespace=.indent_2},out);
    try out.writeByte('\n');try out.flush();
}
test "modifier stays attached to same entity when function reverses"{
    const entities=[_]Entity{.{.id=1,.word="knight"},.{.id=2,.word="lantern"},.{.id=3,.word="castle"}};
    const mods=[_]Modifier{.{.id=1,.word="old",.x=1}};
    var l=Labels{.Sn=&entities,.F=.{.word="carries",.actor=1,.object=2},.Mn=&mods};
    const normal=&[_][]const u8{"the","old","knight","carries","the","lantern"};
    const reversed=&[_][]const u8{"the","lantern","carries","the","old","knight"};
    const misplaced=&[_][]const u8{"the","knight","carries","the","old","lantern"};
    try validateLabels(l,normal);
    try std.testing.expectEqual(Verdict.match,check(l,normal));
    try std.testing.expectEqual(Verdict.wrong_roles,check(l,reversed));
    try std.testing.expectEqual(Verdict.wrong_modifier,check(l,misplaced));
    l.Fr=true;
    try std.testing.expectEqual(Verdict.match,check(l,reversed));
    try std.testing.expectEqual(Verdict.wrong_roles,check(l,normal));
    l.Fr=false;l.Mn=&.{.{.id=1,.word="old",.x=2}};
    try std.testing.expectEqual(Verdict.match,check(l,misplaced));
}
test "invalid reference and ambiguous labels fail instead of guessing"{
    const l=Labels{.Sn=&.{.{.id=1,.word="knight"},.{.id=1,.word="lantern"}},.F=.{.word="carries",.actor=1,.object=2}};
    try std.testing.expectError(error.AmbiguousEntity,validateLabels(l,&.{"knight","carries","lantern"}));
    const x=Labels{.Sn=&.{.{.id=1,.word="knight"}},.F=.{.word="waits",.actor=1},.Fr=true};
    try std.testing.expectError(error.ReversalNeedsObject,validateLabels(x,&.{"the","knight","waits"}));
}
