// Reference [2]: Jason Baldridge and Geert-Jan M. Kruijff, "Multi-Modal
// Combinatory Categorial Grammar," EACL 2003, §2.
// https://aclanthology.org/E03-1036/
// This finite typed CCG fragment uses argument-rightmost X\Y (Y on the
// left) unlike lambek.zig's argument-left notation. Atoms/variables,
// feature renaming and bounded unification are local representations.
const std = @import("std");
const Alloc = std.mem.Allocator;
pub const Direction = enum { forward, backward };
pub const Label = enum { S, N, NP };
pub const Feature = union(enum) { absent, value: u8, variable: u8 };
pub const Atom = struct { label: Label, features: [4]Feature };
pub const Functor = struct { result: *const Category, argument: *const Category, direction: Direction };
pub const Category = union(enum) { atom: Atom, functor: Functor };
pub const Rule = enum { lexical, FA, BA, FC, BC };
pub const Derivation = struct { category: *const Category, rule: Rule };
const max_vars = 64;

fn make(a: Alloc, c: Category) !*const Category {
    const p = try a.create(Category);
    p.* = c;
    return p;
}
pub fn atom(a: Alloc, label: Label, features: [4]Feature) !*const Category {
    return make(a, .{ .atom = .{ .label = label, .features = features } });
}
pub fn functor(a: Alloc, result: *const Category, argument: *const Category, direction: Direction) !*const Category {
    return make(a, .{ .functor = .{ .result = result, .argument = argument, .direction = direction } });
}
fn featureEq(a: Feature, b: Feature) bool {
    return switch (a) {
        .absent => b == .absent,
        .value => |v| b == .value and b.value == v,
        .variable => |v| b == .variable and b.variable == v,
    };
}
pub fn equal(a: *const Category, b: *const Category) bool {
    return switch (a.*) {
        .atom => |x| blk: {
            if (b.* != .atom or x.label != b.atom.label) break :blk false;
            for (x.features, b.atom.features) |u, v| if (!featureEq(u, v)) break :blk false;
            break :blk true;
        },
        .functor => |x| b.* == .functor and x.direction == b.functor.direction and equal(x.result, b.functor.result) and equal(x.argument, b.functor.argument),
    };
}
fn rename(a: Alloc, c: *const Category, delta: u8) anyerror!*const Category {
    switch (c.*) {
        .atom => |x| {
            var f = x.features;
            for (&f) |*v| if (v.* == .variable) {
                v.* = .{ .variable = v.variable + delta };
                if (v.variable >= max_vars) return error.TooManyVariables;
            };
            return atom(a, x.label, f);
        },
        .functor => |x| return functor(a, try rename(a, x.result, delta), try rename(a, x.argument, delta), x.direction),
    }
}
const Env = struct {
    bindings: [max_vars]?Feature = @splat(null),
    fn resolve(self: *const Env, feature: Feature) Feature {
        var f = feature;
        var steps: usize = 0;
        while (f == .variable and self.bindings[f.variable] != null) : (steps += 1) {
            if (steps >= max_vars) unreachable;
            f = self.bindings[f.variable].?;
        }
        return f;
    }
    fn unifyFeature(self: *Env, lhs: Feature, rhs: Feature) bool {
        const x = self.resolve(lhs);
        const y = self.resolve(rhs);
        if (featureEq(x, y)) return true;
        // Feature slots cannot silently unify an absent feature with a value or variable.
        if (x == .absent or y == .absent) return false;
        if (x == .variable) { self.bindings[x.variable] = y; return true; }
        if (y == .variable) { self.bindings[y.variable] = x; return true; }
        return false;
    }
    fn unify(self: *Env, x: *const Category, y: *const Category) bool {
        switch (x.*) {
            .atom => |u| {
                if (y.* != .atom or u.label != y.atom.label) return false;
                for (u.features, y.atom.features) |p,q| if (!self.unifyFeature(p,q)) return false;
                return true;
            },
            .functor => |u| {
                if (y.* != .functor or u.direction != y.functor.direction) return false;
                return self.unify(u.result,y.functor.result) and self.unify(u.argument,y.functor.argument);
            },
        }
    }
};
fn resolveCanonical(a: Alloc, c: *const Category, env: *const Env, map: *[max_vars]?u8, next: *u8) anyerror!*const Category {
    switch (c.*) {
        .atom => |x| {
            var features = x.features;
            for (&features) |*f| {
                f.* = env.resolve(f.*);
                if (f.* == .variable) {
                    const old = f.variable;
                    if (map[old] == null) { map[old] = next.*; next.* += 1; }
                    f.* = .{ .variable = map[old].? };
                }
            }
            return atom(a,x.label,features);
        },
        .functor => |x| return functor(a,try resolveCanonical(a,x.result,env,map,next),try resolveCanonical(a,x.argument,env,map,next),x.direction),
    }
}
fn canonicalResult(a: Alloc, cat: *const Category, env: *const Env) !*const Category {
    var map: [max_vars]?u8 = @splat(null);
    var next: u8 = 0;
    return resolveCanonical(a,cat,env,&map,&next);
}
pub fn canonical(a: Alloc, cat: *const Category) !*const Category {
    return canonicalResult(a,cat,&Env{});
}
fn applyRule(a: Alloc, x: *const Category, y: *const Category, result: *const Category, rule: Rule) !?Derivation {
    var env = Env{};
    if (!env.unify(x,y)) return null;
    return .{.category=try canonicalResult(a,result,&env),.rule=rule};
}
// [2] Directional application and harmonic composition:
// X/Y, Y => X; Y, X\Y => X; X/Y, Y/Z => X/Z;
// Y\Z, X\Y => X\Z. The intermediate types must unify.
// No other CCG combinators are enabled by this function.
pub fn combine(a: Alloc, left: *const Category, right: *const Category, composition: bool, out: *[4]Derivation) !usize {
    // The variables are local to each operand. Scope independently before unification.
    const x = try rename(a,left,0);
    const y = try rename(a,right,32);
    var n: usize = 0;
    if (x.* == .functor and x.functor.direction == .forward) {
        if (try applyRule(a,x.functor.argument,y,x.functor.result,.FA)) |d| {out[n]=d;n+=1;}
    }
    if (y.* == .functor and y.functor.direction == .backward) {
        if (try applyRule(a,x,y.functor.argument,y.functor.result,.BA)) |d| {out[n]=d;n+=1;}
    }
    if (composition and x.*==.functor and y.*==.functor) {
        if (x.functor.direction==.forward and y.functor.direction==.forward) {
            const r=try functor(a,x.functor.result,y.functor.argument,.forward);
            if (try applyRule(a,x.functor.argument,y.functor.result,r,.FC)) |d| {out[n]=d;n+=1;}
        }
        if (x.functor.direction==.backward and y.functor.direction==.backward) {
            const r=try functor(a,y.functor.result,x.functor.argument,.backward);
            if (try applyRule(a,x.functor.result,y.functor.argument,r,.BC)) |d| {out[n]=d;n+=1;}
        }
    }
    return n;
}
const Tokens=std.mem.SplitIterator(u8,.scalar);
fn parseRec(a: Alloc, tok: *Tokens, depth: usize) anyerror!*const Category {
    if (depth>32) return error.InvalidCategory;
    const tag=tok.next() orelse return error.InvalidCategory;
    if (std.mem.eql(u8,tag,"A")) {
        const label=std.meta.stringToEnum(Label,tok.next() orelse return error.InvalidCategory) orelse return error.InvalidCategory;
        var fs:[4]Feature=undefined;
        for (&fs) |*f| {
            const s=tok.next() orelse return error.InvalidCategory;
            if (std.mem.eql(u8,s,"-")) f.*=.absent
            else if (s.len>1 and s[0]=='v') {
                const v=try std.fmt.parseInt(u8,s[1..],10);
                if (v>=32) return error.TooManyVariables;
                f.*=.{.variable=v};
            } else f.*=.{.value=try std.fmt.parseInt(u8,s,10)};
        }
        return atom(a,label,fs);
    }
    if (std.mem.eql(u8,tag,"F")) {
        const d=tok.next() orelse return error.InvalidCategory;
        const direction:Direction=if(std.mem.eql(u8,d,"/")) .forward else if(std.mem.eql(u8,d,"\\")) .backward else return error.InvalidCategory;
        return functor(a,try parseRec(a,tok,depth+1),try parseRec(a,tok,depth+1),direction);
    }
    return error.InvalidCategory;
}
pub fn parse(a: Alloc, s: []const u8) !*const Category {
    var tok=std.mem.splitScalar(u8,s,',');
    const c=try parseRec(a,&tok,0);
    if (tok.next()!=null) return error.InvalidCategory;
    return canonical(a,c);
}
pub fn formatType(w: *std.Io.Writer, c: *const Category) anyerror!void {
    switch(c.*) {
        .atom=>|x|{
            try w.print("{s}[",.{@tagName(x.label)});
            for(x.features,0..) |f,i|{
                if(i!=0) try w.writeByte(',');
                switch(f){.absent=>try w.writeByte('-'),.value=>|v|try w.print("{d}",.{v}),.variable=>|v|try w.print("v{d}",.{v})}
            }
            try w.writeByte(']');
        },
        .functor=>|x|{
            try w.writeByte('(');try formatType(w,x.result);
            try w.writeByte(if(x.direction==.forward) '/' else '\\');
            try formatType(w,x.argument);try w.writeByte(')');
        },
    }
}
test "typed directional application preserves feature bindings and rejects mismatch" {
    var arena=std.heap.ArenaAllocator.init(std.testing.allocator);defer arena.deinit();const a=arena.allocator();
    const det=try parse(a,"F,/,A,NP,v0,5,v1,-,A,N,v0,-,-,-");
    const noun=try parse(a,"A,N,2,-,-,-");
    const np=try parse(a,"A,NP,2,5,v0,-");
    var out:[4]Derivation=undefined;
    try std.testing.expectEqual(@as(usize,1),try combine(a,det,noun,false,&out));
    try std.testing.expect(equal(out[0].category,np));
    const singular_verb=try parse(a,"F,\\,A,S,-,-,-,8,A,NP,1,5,6,-");
    try std.testing.expectEqual(@as(usize,0),try combine(a,np,singular_verb,false,&out));
    const plural_verb=try parse(a,"F,\\,A,S,-,-,-,8,A,NP,2,5,6,-");
    try std.testing.expectEqual(@as(usize,1),try combine(a,np,plural_verb,false,&out));
    try std.testing.expectEqual(Rule.BA,out[0].rule);
}
test "optional harmonic composition, scope and directions" {
    var arena=std.heap.ArenaAllocator.init(std.testing.allocator);defer arena.deinit();const a=arena.allocator();
    var out:[4]Derivation=undefined;
    const x=try parse(a,"F,/,A,S,-,-,-,8,A,NP,1,5,6,-");
    const y=try parse(a,"F,/,A,NP,1,5,6,-,A,N,1,-,-,-");
    try std.testing.expectEqual(@as(usize,0),try combine(a,x,y,false,&out));
    try std.testing.expectEqual(@as(usize,1),try combine(a,x,y,true,&out));
    try std.testing.expectEqual(Rule.FC,out[0].rule);
    const expect=try parse(a,"F,/,A,S,-,-,-,8,A,N,1,-,-,-");
    try std.testing.expect(equal(out[0].category,expect));
    const lx=try parse(a,"F,\\,A,NP,1,5,6,-,A,N,1,-,-,-");
    const ly=try parse(a,"F,\\,A,S,-,-,-,8,A,NP,1,5,6,-");
    try std.testing.expectEqual(@as(usize,1),try combine(a,lx,ly,true,&out));
    try std.testing.expectEqual(Rule.BC,out[0].rule);
}
