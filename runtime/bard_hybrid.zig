// Native root library. No Python interpreter or PyTorch at runtime.
const grammar=@import("grammar_api.zig");
const backbone=@import("backbone.zig");
const heads=@import("heads.zig");
const frontier=@import("frontier.zig");
const jni=@import("jni.zig");
comptime { _=grammar; _=backbone; _=heads; _=frontier; _=jni; }
export fn bard_abi_version() callconv(.c) u32 { return 1; }
test { _=backbone; }
