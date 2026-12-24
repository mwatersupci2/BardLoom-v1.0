// Experimental read-only adapter for exact-order evidence. Does not modify
// the active grammar-only compiler, its cited inference rules or the lexicon.
// Native search outputs tell us which *one* ordering was selected; this
// sidecar tests a supplied ordering via the five existing formal functions.
// See five_formalisms.zig [1]–[5]. No ordering, ranking, or style rule here.
//
// A not_derived state is not automatically an English rejection. Only an
// exact-order CCG completed chart without a root is an explicit negative
// certificate in the caller's DECLARED closed finite CCG fragment. Even
// there the certificate means "no derivation in this grammar", never
// "ungrammatical English". Open-world requests must abstain on this result.
const std = @import("std");
const five = @import("five_formalisms.zig");
const action = @import("action_formalisms.zig");
const lab = @import("action_labels.zig");
const Method = struct { name: []const u8, run: *const fn(std.mem.Allocator, []const five.W) anyerror!five.Result };
const methods = [_]Method{
    .{ .name = "Lambek (1958)", .run = five.lambekOrdered },
    .{ .name = "CCG", .run = five.categorialOrdered },
    .{ .name = "HPSG-inspired", .run = five.hpsgActionOrdered },
    .{ .name = "XTAG-inspired", .run = five.xtagActionOrdered },
    .{ .name = "SimpleNLG-style realization", .run = five.realizationActionOrdered },
};
const Rec = struct {
    method: []const u8,
    state: []const u8,
    trace: []const u8,
    certificate: ?[]const u8 = null,
    words: []const []const u8,
};
const Reply = struct {
    ordered: []const []const u8,
    labels: lab.Labels,
    label_verdict: []const u8,
    coverage: []const u8,
    results: []const Rec,
};
pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    if (args.len < 4 or !std.mem.eql(u8, args[1], "--labels")) return error.ExpectedLabelsAndOrderedWords;
    const labels = (try std.json.parseFromSlice(lab.Labels, a, args[2], .{})).value;
    const words: []const []const u8 = args[3..];
    var buf: [4096]u8 = undefined;
    var wr = std.Io.File.stdout().writer(init.io, &buf);
    const out = &wr.interface;
    var recs: [methods.len]Rec = undefined;
    var reply = Reply{ .ordered = words, .labels = labels, .coverage = "unsupported", .label_verdict = "unsupported_structure", .results = &recs };
    for (methods, 0..) |m, i| recs[i] = .{ .method = m.name, .state = "abstain", .trace = "Unknown lexical item, unsupported length or binding scope.", .words = &.{} };
    // Unknown vocabulary/length or invalid labels are not grammar denials.
    if (try five.lookup(a, try action.loadLexicon(a), words)) |ws| {
        const base = lab.validate(a, labels, words) catch null;
        if (base) |b| {
            const verdict = lab.check(labels, b, words);
            reply.label_verdict = @tagName(verdict);
            // Explicit binding mismatches remain separate from the five
            // grammar determinations. We do not use labels as a grammar test.
            if (verdict == .match or verdict == .wrong_roles or verdict == .wrong_modifier) {
                reply.coverage = if (verdict == .match) "label_compatible_known_lexicon" else "known_lexicon_binding_mismatch";
                for (methods, 0..) |m, i| {
                    const r = try m.run(a, ws);
                    recs[i] = .{
                        .method = m.name, .state = @tagName(r.state),
                        .trace = r.trace,
                        // The existing compiler explicitly abstains on state
                        // or span bounds; not_derived means completed chart
                        // within the fixed lexical categories and rules.
                        // Scope eligibility remains a caller policy.
                        .certificate = if (std.mem.eql(u8, m.name, "CCG") and r.state == .not_derived and verdict == .match) "closed_finite_ccg_chart_no_root" else null,
                        .words = if (r.state == .derived) try a.dupe([]const u8, r.words[0..r.n]) else &.{},
                    };
                }
            }
        }
    }
    try std.json.Stringify.value(reply, .{}, out);
    try out.writeByte('\n');
    try out.flush();
}
