//! Thin CLI of the BWRE/1 Zig port.
const std = @import("std");
const engine = @import("engine.zig");

pub fn main() !u8 {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();

    const argv = try std.process.argsAlloc(alloc);
    var scene_path: ?[]const u8 = null;
    var events_path: ?[]const u8 = null;
    var lang: []const u8 = "zig";
    var i: usize = 1;
    while (i < argv.len) : (i += 1) {
        const a = argv[i];
        if (std.mem.eql(u8, a, "--scene") and i + 1 < argv.len) {
            i += 1;
            scene_path = argv[i];
        } else if (std.mem.eql(u8, a, "--events") and i + 1 < argv.len) {
            i += 1;
            events_path = argv[i];
        } else if (std.mem.eql(u8, a, "--lang") and i + 1 < argv.len) {
            i += 1;
            lang = argv[i];
        }
    }
    const sp = scene_path orelse {
        std.debug.print("usage: bwre --scene <path.scene> [--events <path.events>] [--lang <id>]\n", .{});
        return 2;
    };
    const text = try std.fs.cwd().readFileAlloc(alloc, sp, 1 << 20);
    const sc = try engine.parseScene(alloc, text);
    var events = std.ArrayList(engine.Event).init(alloc);
    if (events_path) |ep| {
        const et = try std.fs.cwd().readFileAlloc(alloc, ep, 1 << 20);
        events = try engine.parseEvents(alloc, et);
    }
    const out = try engine.canonical(alloc, &sc, events.items, lang);
    try std.io.getStdOut().writeAll(out);
    return 0;
}
