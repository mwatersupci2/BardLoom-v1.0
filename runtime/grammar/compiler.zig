// Reference [2]: Baldridge and Kruijff (2003), CCG §2;
// https://aclanthology.org/E03-1036/. See calculus.zig for the rules.
// Our bounded bottom-up span chart is the independent implementation of
// these composition rules; it is not copied from the published parser.
// Lexical weights, random pools and deterministic tie breaking are local.
const std=@import("std");
const c=@import("calculus.zig");
const lambek=@import("lambek.zig");
const Alloc=std.mem.Allocator;
const max_len=12;
const max_states=5000;
pub const Word=struct{name:[]const u8,types:std.ArrayList(*const c.Category)=.empty};
pub const Choice=struct{word:[]const u8,cat:*const c.Category,score:f64};
pub const Proof=struct{cat:*const c.Category,rule:c.Rule,word:?[]const u8=null,left:?*const Proof=null,right:?*const Proof=null};
const Item=struct{cat:*const c.Category,score:f64,len:usize,words:[max_len][]const u8,proof:*const Proof};
const Bucket=std.ArrayList(Item);
pub const Result=union(enum){derived:Item,not_derived,abstain};

pub fn loadLexicon(a:Alloc)![]Word{
    var words:std.ArrayList(Word)=.empty;
    var lines=std.mem.splitScalar(u8,@embedFile("lexicon.tsv"),'\n');
    while(lines.next())|line|{
        if(line.len==0)continue;
        const tab=std.mem.indexOfScalar(u8,line,'\t') orelse return error.InvalidLexicon;
        const name=line[0..tab];
        const t=try c.parse(a,line[tab+1..]);
        if(words.items.len==0 or !std.mem.eql(u8,words.items[words.items.len-1].name,name)){
            try words.append(a,.{.name=name});
        }
        try words.items[words.items.len-1].types.append(a,t);
    }
    return words.toOwnedSlice(a);
}
fn lexBefore(a:Item,b:Item)bool{
    for(a.words[0..a.len],b.words[0..b.len])|x,y|{
        switch(std.mem.order(u8,x,y)){.lt=>return true,.gt=>return false,.eq=>{}}
    }
    return false;
}
fn prefer(a:Item,b:Item)bool{
    return a.score>b.score or (a.score==b.score and lexBefore(a,b));
}
fn put(a:Alloc,bucket:*Bucket,item:Item,count:*usize)!bool{
    for(bucket.items)|*old|{
        if(c.equal(old.cat,item.cat)){
            if(prefer(item,old.*))old.*=item;
            return true;
        }
    }
    if(count.*>=max_states)return false;
    try bucket.append(a,item);count.*+=1;return true;
}
fn newProof(a:Alloc,p:Proof)!*const Proof{const v=try a.create(Proof);v.*=p;return v;}
// [2] Chart recurrence: for each contiguous interval [i,j), combine every
// typed item on [i,k) with every typed item on [k,j), i<k<j. Keep the
// highest summed lexical score per equivalent category. A root S is a
// structural derivation; bounded search can abstain. The scoring policy is
// our own and does not constitute a theorem about meaning or prose.
pub fn compile(a:Alloc,lattice:[]const []const Choice,composition:bool)!Result{
    const n=lattice.len;if(n==0 or n>max_len)return .abstain;
    var chart:[max_len][max_len+1]Bucket=undefined;
    for(&chart)|*row|for(row)|*b|{b.*=.empty;};
    var count:usize=0;
    for(lattice,0..)|slot,i|{
        if(slot.len==0 or slot.len>2048)return .abstain;
        for(slot)|choice|{
            if(!std.math.isFinite(choice.score) or choice.word.len==0)return .abstain;
            const t=choice.cat;
            const p=try newProof(a,.{.cat=t,.rule=.lexical,.word=choice.word});
            var item:Item=.{.cat=t,.score=choice.score,.len=1,.words=undefined,.proof=p};
            item.words[0]=choice.word;
            if(!try put(a,&chart[i][i+1],item,&count))return .abstain;
        }
    }
    var span:usize=2;
    while(span<=n):(span+=1){
        var i:usize=0;
        while(i+span<=n):(i+=1){
            const j=i+span;
            var k=i+1;
            while(k<j):(k+=1){
                for(chart[i][k].items)|left|for(chart[k][j].items)|right|{
                    var out:[4]c.Derivation=undefined;
                    const nr=try c.combine(a,left.cat,right.cat,composition,&out);
                    for(out[0..nr])|d|{
                        const p=try newProof(a,.{.cat=d.category,.rule=d.rule,.left=left.proof,.right=right.proof});
                        var item:Item=.{.cat=d.category,.score=left.score+right.score,.len=left.len+right.len,.words=undefined,.proof=p};
                        @memcpy(item.words[0..left.len],left.words[0..left.len]);
                        @memcpy(item.words[left.len..item.len],right.words[0..right.len]);
                        if(!try put(a,&chart[i][j],item,&count))return .abstain;
                    }
                };
            }
        }
    }
    var best:?Item=null;
    for(chart[0][n].items)|item|{
        if(item.cat.*!=.atom or item.cat.atom.label!=.S)continue;
        if(best==null or prefer(item,best.?))best=item;
    }
    return if(best)|v| .{.derived=v} else .not_derived;
}
pub fn formatProof(w:*std.Io.Writer,p:*const Proof)!void{
    try w.writeByte('(');try w.print("{s} ",.{@tagName(p.rule)});try c.formatType(w,p.cat);
    if(p.word)|word|try w.print(" {s}",.{word});
    if(p.left)|l|{try w.writeByte(' ');try formatProof(w,l);}
    if(p.right)|r|{try w.writeByte(' ');try formatProof(w,r);}
    try w.writeByte(')');
}
fn gatherLeaves(a:Alloc,p:*const Proof,out:*std.ArrayList(*const lambek.Type))anyerror!void{
    if(p.rule==.lexical){try out.append(a,try lambek.project(a,p.cat));return;}
    if(p.left)|left|try gatherLeaves(a,left,out);
    if(p.right)|right|try gatherLeaves(a,right,out);
}
pub fn randomSentence(a:Alloc,pool:[]const Word,n:usize,random:std.Random)!Result{
    var lattice:[max_len][]const Choice=undefined;
    for(0..n)|i|{
        var slot:std.ArrayList(Choice)=.empty;
        for(pool)|w|{
            const score=random.float(f64)*2-1;
            for(w.types.items)|t|try slot.append(a,.{.word=w.name,.cat=t,.score=score});
        }
        lattice[i]=slot.items;
    }
    return compile(a,lattice[0..n],false);
}
const Config=struct{seed:u64=1958,paragraphs:usize=5,sentences:usize=4,min:usize=3,max:usize=9,proofs:bool=false,lambek_verify:bool=false,thesaurus:bool=false};
fn findWord(words:[]const Word,s:[]const u8)?Word{
    for(words)|w|if(std.mem.eql(u8,w.name,s))return w;
    return null;
}
pub fn main(init:std.process.Init)!void{
    const args=try init.minimal.args.toSlice(init.arena.allocator());
    var cfg=Config{};var i:usize=1;
    while(i<args.len):(i+=1){
        const arg=args[i];
        if(std.mem.eql(u8,arg,"--proofs")){cfg.proofs=true;continue;}
        if(std.mem.eql(u8,arg,"--lambek")){cfg.lambek_verify=true;continue;}
        if(std.mem.eql(u8,arg,"--thesaurus")){cfg.thesaurus=true;continue;}
        if(i+1>=args.len)return error.ExpectedValue;
        i+=1;const val=args[i];
        if(std.mem.eql(u8,arg,"--seed"))cfg.seed=try std.fmt.parseInt(u64,val,10)
        else if(std.mem.eql(u8,arg,"--paragraphs"))cfg.paragraphs=try std.fmt.parseInt(usize,val,10)
        else if(std.mem.eql(u8,arg,"--sentences"))cfg.sentences=try std.fmt.parseInt(usize,val,10)
        else if(std.mem.eql(u8,arg,"--min-words"))cfg.min=try std.fmt.parseInt(usize,val,10)
        else if(std.mem.eql(u8,arg,"--max-words"))cfg.max=try std.fmt.parseInt(usize,val,10)
        else return error.UnknownArgument;
    }
    if(cfg.paragraphs<1 or cfg.paragraphs>20 or cfg.sentences<1 or cfg.sentences>12 or cfg.min<3 or cfg.max<cfg.min or cfg.max>max_len)return error.Bounds;
    const a=init.arena.allocator();const words=try loadLexicon(a);
    var prng=std.Random.DefaultPrng.init(cfg.seed);const random=prng.random();
    var buf:[4096]u8=undefined;var writer=std.Io.File.stdout().writer(init.io,&buf);const out=&writer.interface;
    try out.print("Standalone Zig CCG fragment | seed={d} | {d} lexical word forms | no neural inference\n\n",.{cfg.seed,words.len});
    for(0..cfg.paragraphs)|p|{
        var para_arena=std.heap.ArenaAllocator.init(init.gpa);defer para_arena.deinit();const pa=para_arena.allocator();
        var pool:std.ArrayList(Word)=.empty;
        const fixed=[_] []const u8{"the","and","but","he","she","they"};
        for(fixed)|w|try pool.append(pa,findWord(words,w).?);
        // Randomly choose a shared word pool for the paragraph; identical pool in every slot.
        // No predefined sentence templates or semantic selection.
        if(cfg.thesaurus){
            var lines=std.mem.splitScalar(u8,@embedFile("thesaurus-groups.tsv"),'\n');
            var groups:std.ArrayList([]const u8)=.empty;
            while(lines.next())|line|if(line.len>0){try groups.append(pa,line);};
            const g=groups.items[random.intRangeLessThan(usize,0,groups.items.len)];
            const tab=std.mem.indexOfScalar(u8,g,'\t') orelse return error.InvalidLexicon;
            try out.print("Thesaurus pool: {s} [related terms; not automatic equivalents]\n",.{g[0..tab]});
            var names=std.mem.splitScalar(u8,g[tab+1..],',');
            while(names.next())|name|{
                if(findWord(words,name))|w|if(findWord(pool.items,w.name)==null){try pool.append(pa,w);};
            }
        }
        while(pool.items.len<42){
            const w=words[random.intRangeLessThan(usize,0,words.len)];
            if(findWord(pool.items,w.name)==null)try pool.append(pa,w);
        }
        try out.print("Paragraph {d}\n",.{p+1});
        for(0..cfg.sentences)|_|{
            var sentence_arena=std.heap.ArenaAllocator.init(init.gpa);defer sentence_arena.deinit();const sa=sentence_arena.allocator();
            const n=random.intRangeAtMost(usize,cfg.min,cfg.max);
            const result=try randomSentence(sa,pool.items,n,random);
            switch(result){
                .derived=>|item|{
                    for(item.words[0..item.len],0..)|w,j|{
                        if(j!=0)try out.writeByte(' ');
                        if(j==0 or std.mem.eql(u8,w,"mara") or std.mem.eql(u8,w,"elin") or std.mem.eql(u8,w,"tern") or std.mem.eql(u8,w,"i")){try out.writeByte(std.ascii.toUpper(w[0]));try out.writeAll(w[1..]);}
                        else try out.writeAll(w);
                    }
                    try out.writeAll(". ");
                    if(cfg.proofs){try out.writeAll("\nProof: ");try formatProof(out,item.proof);try out.writeByte('\n');}
                    if(cfg.lambek_verify){
                        var leaves:std.ArrayList(*const lambek.Type)=.empty;
                        try gatherLeaves(sa,item.proof,&leaves);
                        const result2=try lambek.prove(sa,leaves.items,try lambek.at(sa,"S"),100000);
                        try out.print("\nLambek cut-free projection: {s}\n",.{@tagName(result2)});
                    }
                },
                .not_derived=>try out.writeAll("[No derivation] "),
                .abstain=>try out.writeAll("[Abstained] "),
            }
        }
        try out.writeAll("\n\n");try out.flush();
    }
}
fn choices(a:Alloc,words:[]const Word,names:[]const []const u8,scores:[]const f64)![]const Choice{
    var out:std.ArrayList(Choice)=.empty;
    for(names,scores)|name,score|{
        const w=findWord(words,name) orelse return error.UnknownWord;
        for(w.types.items)|t|try out.append(a,.{.word=name,.cat=t,.score=score});
    }
    return out.toOwnedSlice(a);
}
test "weighted typed chart rejects high score invalid agreement and returns proof"{
    var arena=std.heap.ArenaAllocator.init(std.testing.allocator);defer arena.deinit();const a=arena.allocator();
    const words=try loadLexicon(a);
    const lattice=[_] []const Choice{
        try choices(a,words,&.{"the"},&.{0}),
        try choices(a,words,&.{"knight","knights"},&.{1,3}),
        try choices(a,words,&.{"waits","wait"},&.{8,0}),
    };
    const result=try compile(a,&lattice,false);
    try std.testing.expect(result==.derived);
    try std.testing.expectEqualStrings("knight",result.derived.words[1]);
    try std.testing.expectEqualStrings("waits",result.derived.words[2]);
    try std.testing.expectEqual(@as(f64,9),result.derived.score);
}
test "transitive argument structure and noun case"{
    var arena=std.heap.ArenaAllocator.init(std.testing.allocator);defer arena.deinit();const a=arena.allocator();
    const words=try loadLexicon(a);
    const l=[_] []const Choice{try choices(a,words,&.{"he"},&.{0}),try choices(a,words,&.{"sees"},&.{0}),try choices(a,words,&.{"her"},&.{0})};
    try std.testing.expect((try compile(a,&l,false))==.derived);
    const invalid=[_] []const Choice{try choices(a,words,&.{"him"},&.{0}),try choices(a,words,&.{"sees"},&.{0}),try choices(a,words,&.{"her"},&.{0})};
    try std.testing.expect((try compile(a,&invalid,false))==.not_derived);
}
