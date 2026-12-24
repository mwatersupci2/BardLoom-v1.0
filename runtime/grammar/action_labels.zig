// Bard extension of the user's Sn/Mnx/Fr label contract.
// Mn.target makes x's namespace explicit (entity=Sx, function=Fx).
// F1 is the only supported event in this pilot; an F1 manner modifier remains
// attached to F1 even if Fr reverses actor/object. Labels are a semantic
// search constraint, not a derivation or a world-fact validator.
const std=@import("std");
const lab=@import("labeled_formalisms.zig");
pub const Entity=std.meta.Child(@FieldType(lab.Labels,"Sn"));
const BaseModifier=std.meta.Child(@FieldType(lab.Labels,"Mn"));
pub const Target=enum{entity,function};
pub const Modifier=struct{id:u16,word:[]const u8,x:u16,target:Target=.entity};
pub const Function=struct{id:u16=1,word:[]const u8,actor:u16,object:?u16=null};
pub const Labels=struct{Sn:[]const Entity,F:Function,Mn:[]const Modifier=&.{},Fr:bool=false};
pub const Verdict=lab.Verdict;
pub const adverbs=[_] []const u8{"quietly","slowly","swiftly","softly","gently","carefully","quickly","boldly","silently"};
fn eq(a:[]const u8,b:[]const u8)bool{return std.ascii.eqlIgnoreCase(a,b);}
pub fn isAdverb(w:[]const u8)bool{for(adverbs)|v|if(eq(w,v))return true;return false;}
pub fn coreLabels(a:std.mem.Allocator,l:Labels)!lab.Labels{
    var ms:std.ArrayList(BaseModifier)=.empty;
    for(l.Mn)|m|if(m.target==.entity){try ms.append(a,.{.id=m.id,.word=m.word,.x=m.x});};
    return .{.Sn=l.Sn,.F=.{.word=l.F.word,.actor=l.F.actor,.object=l.F.object},.Mn=try ms.toOwnedSlice(a),.Fr=l.Fr};
}
fn locate(words:[]const []const u8,w:[]const u8)?usize{
    var pos:?usize=null;for(words,0..)|x,i|if(eq(w,x)){if(pos!=null)return null;pos=i;};return pos;
}
fn functionModifier(l:Labels,w:[]const u8)bool{for(l.Mn)|m|if(m.target==.function and eq(w,m.word))return true;return false;}
pub fn validate(a:std.mem.Allocator,l:Labels,bag:[]const []const u8)!lab.Labels{
    if(l.F.id!=1)return error.SingleFunctionOnly;
    for(l.Mn,0..)|m,i|{
        if(m.id==0 or locate(bag,m.word)==null)return error.InvalidModifier;
        for(l.Mn[0..i])|p|if(p.id==m.id or eq(p.word,m.word))return error.AmbiguousModifier;
        if(m.target==.function and (m.x!=l.F.id or !isAdverb(m.word)))return error.InvalidFunctionModifier;
        if(m.target==.entity and isAdverb(m.word))return error.AdverbCannotModifyEntity;
    }
    for(bag)|w|if(isAdverb(w) and !functionModifier(l,w))return error.UnboundActionModifier;
    const base=try coreLabels(a,l);
    try lab.validateLabels(base,bag);
    return base;
}
pub fn check(l:Labels,base:lab.Labels,words:[]const []const u8)Verdict{
    if(words.len==0 or words.len>8)return .unsupported_structure;
    const vi=locate(words,l.F.word) orelse return .unsupported_structure;
    var pre=vi;while(pre>0 and functionModifier(l,words[pre-1]))pre-=1;
    var post=words.len;while(post>vi+1 and functionModifier(l,words[post-1]))post-=1;
    for(l.Mn)|m|{
        if(m.target!=.function)continue;
        const j=locate(words,m.word) orelse return .unsupported_structure;
        if(!((j>=pre and j<vi) or j>=post))return .wrong_modifier;
    }
    var core:[8][]const u8=undefined;var n:usize=0;
    for(words,0..)|w,i|{if((i>=pre and i<vi) or i>=post)continue;core[n]=w;n+=1;}
    return lab.check(base,core[0..n]);
}
