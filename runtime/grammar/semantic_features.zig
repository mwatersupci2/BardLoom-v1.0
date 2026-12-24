// Limited, original HPSG-inspired flat feature/valency layer.
// The bitset intersection is the finite-disjunction mechanism described by
// Proudian & Pollard 1985 §1. This is not a complete HPSG grammar.
// Literal scene-profile constraints are explicitly distinct from English syntax.
// Reference [3]: Derek Proudian and Carl Pollard, "Parsing Head-Driven
// Phrase Structure Grammar," ACL 1985, 167-171, §1.
// https://aclanthology.org/P85-1021/
// Here finite feature alternatives are masks; unification narrows by
// intersection and fails if empty. Predicate valency must be discharged.
// Domain names and literal semantic constraints are Bard-specific test
// assumptions; they are not universal linguistic rules or HPSG's full
// feature-structure formalism. Fantasy world rules may differ.
const std=@import("std");
pub const Domain=enum(u3){person,animal,plant,landscape,artifact,substance,abstract_kind};
pub const Mask=u8;
pub fn bit(d:Domain)Mask{return @as(Mask,1)<<@intFromEnum(d);}
pub const human=bit(.person);
pub const animal=bit(.animal);
pub const living=human|animal;
pub const physical=living|bit(.plant)|bit(.landscape)|bit(.artifact)|bit(.substance);
pub const tangible=bit(.artifact)|bit(.plant)|bit(.animal)|bit(.substance);
pub const all=physical|bit(.abstract_kind);
pub fn unify(x:Mask,y:Mask)?Mask{const both=x&y;return if(both==0)null else both;}
pub const Tense=enum{present,past};
pub const Entity=struct{id:u16,domains:Mask};
pub const Predicate=struct{lemma:u16,tense:Tense,subject:Mask,object:?Mask=null};
pub const Event=struct{lemma:u16,tense:Tense,agent:Entity,patient:?Entity=null};
pub const Valency=struct{predicate:Predicate,patient:?Entity=null};
pub fn bindObject(v:Valency,e:Entity)?Valency{
    if(v.patient!=null)return null;
    const m=v.predicate.object orelse return null;
    const typed=unify(m,e.domains) orelse return null;
    return .{.predicate=v.predicate,.patient=.{.id=e.id,.domains=typed}};
}
pub fn bindSubject(v:Valency,e:Entity)?Event{
    if(v.predicate.object!=null and v.patient==null)return null;
    const typed=unify(v.predicate.subject,e.domains) orelse return null;
    return .{.lemma=v.predicate.lemma,.tense=v.predicate.tense,.agent=.{.id=e.id,.domains=typed},.patient=v.patient};
}
test "HPSG-inspired mask intersection and conflict" {
    try std.testing.expectEqual(@as(?Mask,human),unify(human|animal,human));
    try std.testing.expectEqual(@as(?Mask,null),unify(living,bit(.artifact)));
    try std.testing.expectEqual(@as(?Mask,animal),unify(all,animal));
}
test "head valency rejects missing complement and incompatible literal arguments" {
    const carry=Predicate{.lemma=1,.tense=.present,.subject=living,.object=tangible};
    const man=Entity{.id=1,.domains=human};const wheel=Entity{.id=2,.domains=bit(.artifact)};
    const shadow=Entity{.id=3,.domains=bit(.abstract_kind)};
    try std.testing.expect(bindSubject(.{.predicate=carry},man)==null);
    try std.testing.expect(bindObject(.{.predicate=carry},shadow)==null);
    const v=bindObject(.{.predicate=carry},wheel).?;
    try std.testing.expect(bindSubject(v,wheel)==null);
    const event=bindSubject(v,man).?;
    try std.testing.expectEqual(@as(u16,1),event.agent.id);
    try std.testing.expectEqual(@as(u16,2),event.patient.?.id);
    try std.testing.expect(bindObject(v,wheel)==null);
}
test "intransitive, broad ambiguous feature and narrowed head requirement" {
    const weep=Predicate{.lemma=2,.tense=.past,.subject=human};
    const uncertain=Entity{.id=3,.domains=human|bit(.abstract_kind)};
    const event=bindSubject(.{.predicate=weep},uncertain).?;
    try std.testing.expectEqual(human,event.agent.domains);
    try std.testing.expect(event.patient==null);
    try std.testing.expect(bindObject(.{.predicate=weep},uncertain)==null);
}
