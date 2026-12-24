const std=@import("std");
const grammar=@import("grammar/grammar_abi.zig");
pub export fn bard_grammar_json(request:[*]const u8,n:usize,out:[*]u8,cap:usize) callconv(.c) i64 {
    if(n==0 or n>65536)return -1;
    var arena=std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const r=grammar.compileJson(arena.allocator(),request[0..n]) catch return -2;
    if(cap>=r.len)@memcpy(out[0..r.len],r);
    return @intCast(r.len);
}
