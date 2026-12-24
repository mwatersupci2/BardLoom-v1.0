// Grammar-only candidate generator. Handwritten stylistic ranking intentionally
// removed from active source at the user's direction, Dec 24, 2026. Candidate
// exploration seeded without stylistic ordering; neural scoring owns preference.
// Five underlying functions remain
// independently proved, not a shared grammar assertion. Sources [1]-[5]
// in five_formalisms.zig; function labels are local application constraints.
// Adverb lexical category VP/VP or VP\VP (finite VP=S\NP in CCG notation);
// consult Baldridge & Kruijff (2003) §2 for directional composition and
// their medial-adverb example. We purposefully do NOT implement that more
// general crossing construction: pre-verb or clause-final only.
// Lexical POS evidence for nine manner adverbs: exact PD Chambers's
// Twentieth Century Dictionary subentries, action-lexical-evidence.json.
const std=@import("std");
const five=@import("five_formalisms.zig");
const lbl=@import("action_labels.zig");
const old=@import("labeled_formalisms.zig");
const ccg=@import("compiler.zig");
const calc=@import("calculus.zig");
const limit=8;
// finite VP shared variables ensure that number/person agreement is preserved
const vp="F,\\,A,S,-,-,-,8,A,NP,v0,v1,6,-";
pub fn loadLexicon(a:std.mem.Allocator)![]ccg.Word{
    var w:std.ArrayList(ccg.Word)=.empty;try w.appendSlice(a,try ccg.loadLexicon(a));
    for(lbl.adverbs)|name|{
        var x=ccg.Word{.name=name};
        try x.types.append(a,try calc.parse(a,"F,/,"++vp++","++vp));
        try x.types.append(a,try calc.parse(a,"F,\\,"++vp++","++vp));
        try w.append(a,x);
    }
    return w.toOwnedSlice(a);
}
const Order=struct{ids:[limit]usize=undefined,n:usize};
const Pool=std.ArrayList(Order);
fn orders(a:std.mem.Allocator,ws:[]const five.W,l:lbl.Labels,base:old.Labels,p:*Pool,chosen:*Order,used:*[limit]bool,i:usize)anyerror!void{
    if(i==ws.len){
        var words:[limit][]const u8=undefined;
        for(chosen.ids[0..ws.len],0..)|j,k|words[k]=ws[j].word;
        if(lbl.check(l,base,words[0..ws.len])==.match)try p.append(a,chosen.*);
        return;
    }
    for(ws,0..)|w,j|{
        if(used[j])continue;
        var dup=false;for(ws[0..j],0..)|prev,k|if(!used[k] and std.mem.eql(u8,w.word,prev.word)){dup=true;break;};
        if(dup)continue;chosen.ids[i]=j;used[j]=true;try orders(a,ws,l,base,p,chosen,used,i+1);used[j]=false;
    }
}
fn pool(a:std.mem.Allocator,ws:[]const five.W,l:lbl.Labels,base:old.Labels)![]Order{
    var p:Pool=.empty;var chosen=Order{.n=ws.len};var used:[limit]bool=@splat(false);
    try orders(a,ws,l,base,&p,&chosen,&used,0);return p.toOwnedSlice(a);
}
const M=struct{label:[]const u8,run:*const fn(std.mem.Allocator,[]const five.W)anyerror!five.Result};
const methods=[_]M{
    .{.label="Lambek (1958)",.run=five.lambekOrdered},
    .{.label="CCG",.run=five.categorialOrdered},
    .{.label="HPSG-inspired",.run=five.hpsgActionOrdered},
    .{.label="XTAG-inspired",.run=five.xtagActionOrdered},
    .{.label="SimpleNLG-style realization",.run=five.realizationActionOrdered},
};
fn select(a:std.mem.Allocator,ws:[]const five.W,poss:[]const Order,m:M,seed:u64)!five.Result{
    const shuffled=try a.dupe(Order,poss);var rng=std.Random.DefaultPrng.init(seed);rng.random().shuffle(Order,shuffled);
    var attempts:usize=0;var uncertain=false;
    for(shuffled)|o|{
        if(attempts>=512){uncertain=true;break;}
        var arena=std.heap.ArenaAllocator.init(a);defer arena.deinit();const b=arena.allocator();
        var order:[limit]five.W=undefined;for(o.ids[0..o.n],0..)|j,k|order[k]=ws[j];
        attempts+=1;const r=try m.run(b,order[0..o.n]);
        if(r.state==.derived){var out=r;out.trace=try a.dupe(u8,r.trace);out.attempts=attempts;return out;}
        uncertain=uncertain or r.state==.abstain;
    }
    return .{.state=if(uncertain).abstain else .not_derived,.attempts=attempts,.trace="No independently derived label-compatible VP order."};
}
const Rec=struct{method:[]const u8,state:[]const u8,words:[]const []const u8,verdict:lbl.Verdict,trace:[]const u8,attempts:usize};
pub fn main(init:std.process.Init)!void{
    const a=init.arena.allocator();const args=try init.minimal.args.toSlice(a);var seed:u64=1958;var i:usize=1;var labels:?lbl.Labels=null;
    while(i<args.len){
        if(std.mem.eql(u8,args[i],"--seed")){if(i+1>=args.len)return error.MissingSeed;seed=try std.fmt.parseInt(u64,args[i+1],10);i+=2;continue;}
        if(std.mem.eql(u8,args[i],"--labels")){if(i+1>=args.len)return error.MissingLabels;labels=(try std.json.parseFromSlice(lbl.Labels,a,args[i+1],.{})).value;i+=2;continue;}
        break;
    }
    const l=labels orelse return error.MissingLabels;const bag=args[i..];const base=try lbl.validate(a,l,bag);
    const ws=try five.lookup(a,try loadLexicon(a),bag) orelse return error.UnknownWordOrLength;
    const poss=try pool(a,ws,l,base);var rs:std.ArrayList(Rec)=.empty;var count:usize=0;
    for(methods,0..)|m,j|{
        const r=try select(a,ws,poss,m,seed^(@as(u64,@intCast(j+1))*0x11));
        const v=if(r.state==.derived)lbl.check(l,base,r.words[0..r.n]) else .no_derivation;
        if(r.state==.derived and v!=.match)return error.DirectedConstraintViolation;
        if(v==.match)count+=1;
        try rs.append(a,.{.method=m.label,.state=@tagName(r.state),.words=try a.dupe([]const u8,r.words[0..r.n]),.verdict=v,.trace=r.trace,.attempts=r.attempts});
    }
    var buf:[4096]u8=undefined;var wr=std.Io.File.stdout().writer(init.io,&buf);const out=&wr.interface;
    try std.json.Stringify.value(.{.seed=seed,.input=bag,.labels=l,.results=rs.items,.matches=count,.denominator=methods.len,.label_compatible_orders=poss.len,.scope="One explicitly bound finite event, action modifiers at VP edge, independent grammar proofs; no stylistic ranking. No world feasibility claim."},.{.whitespace=.indent_2},out);
    try out.writeByte('\n');try out.flush();
}
test "five independent derivations of intransitive and transitive manner modifiers"{
    var arena=std.heap.ArenaAllocator.init(std.testing.allocator);defer arena.deinit();const a=arena.allocator();
    const lex=try loadLexicon(a);
    const ss=&[_]struct{bag:[]const []const u8,json:[]const u8}{
        .{.bag=&.{"she","waits","quietly"},.json="{\"Sn\":[{\"id\":1,\"word\":\"she\"}],\"F\":{\"id\":1,\"word\":\"waits\",\"actor\":1},\"Mn\":[{\"id\":1,\"word\":\"quietly\",\"x\":1,\"target\":\"function\"}]}"},
        .{.bag=&.{"the","old","knight","carries","the","lantern","carefully"},.json="{\"Sn\":[{\"id\":1,\"word\":\"knight\"},{\"id\":2,\"word\":\"lantern\"}],\"F\":{\"id\":1,\"word\":\"carries\",\"actor\":1,\"object\":2},\"Mn\":[{\"id\":1,\"word\":\"old\",\"x\":1,\"target\":\"entity\"},{\"id\":2,\"word\":\"carefully\",\"x\":1,\"target\":\"function\"}]}"},
    };
    for(ss)|s|{
        const l=(try std.json.parseFromSlice(lbl.Labels,a,s.json,.{})).value;
        const base=try lbl.validate(a,l,s.bag);const ws=(try five.lookup(a,lex,s.bag)).?;const p=try pool(a,ws,l,base);
        try std.testing.expect(p.len>=2);
        for(methods,0..)|m,j|{
            const r=try select(a,ws,p,m,1958+@as(u64,@intCast(j)));
            try std.testing.expectEqual(@as(@TypeOf(r.state),.derived),r.state);
            try std.testing.expectEqual(lbl.Verdict.match,lbl.check(l,base,r.words[0..r.n]));
        }
    }
}
test "reject wrong attachment and preserve agreement"{
    var arena=std.heap.ArenaAllocator.init(std.testing.allocator);defer arena.deinit();const a=arena.allocator();
    const l=(try std.json.parseFromSlice(lbl.Labels,a,"{\"Sn\":[{\"id\":1,\"word\":\"wolves\"}],\"F\":{\"id\":1,\"word\":\"runs\",\"actor\":1},\"Mn\":[{\"id\":1,\"word\":\"quietly\",\"x\":1,\"target\":\"function\"}]}",.{})).value;
    const bag=&[_][]const u8{"the","wolves","runs","quietly"};
    const base=try lbl.validate(a,l,bag);
    try std.testing.expectEqual(lbl.Verdict.wrong_modifier,lbl.check(l,base,&.{"the","quietly","wolves","runs"}));
    const ws=(try five.lookup(a,try loadLexicon(a),bag)).?;const p=try pool(a,ws,l,base);
    for(methods)|m|try std.testing.expect((try select(a,ws,p,m,1958)).state!=.derived);
}
