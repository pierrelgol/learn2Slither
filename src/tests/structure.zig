const std = @import("std");

fn expectNoImport(source: []const u8, names: []const []const u8) !void {
    for (names) |name| {
        try std.testing.expectEqual(null, std.mem.find(u8, source, name));
    }
}

test "IV.6: the agent knows only states, rewards and actions" {
    try expectNoImport(@embedFile("../Agent.zig"), &.{ "Board.zig", "interpreter.zig", "Session.zig", "display.zig" });
}

test "IV.6: the environment does not know the interpreter or the agent" {
    try expectNoImport(@embedFile("../Board.zig"), &.{ "Agent.zig", "interpreter.zig", "Session.zig", "display.zig" });
}

test "IV.6: the interpreter does not know the agent" {
    try expectNoImport(@embedFile("../interpreter.zig"), &.{ "Agent.zig", "Session.zig", "display.zig" });
}
