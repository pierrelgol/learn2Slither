const std = @import("std");
const support = @import("support.zig");
const Agent = @import("../Agent.zig");

fn expectSessionCount(path: []const u8, session_count: u32) !void {
    const agent: Agent = try .load(support.io, support.gpa, path);
    try std.testing.expectEqual(session_count, agent.session_count);
}

test "V: the models folder holds models trained with 1, 10, 100 and more sessions" {
    try expectSessionCount("models/1sess.txt", 1);
    try expectSessionCount("models/10sess.txt", 10);
    try expectSessionCount("models/100sess.txt", 100);
    try expectSessionCount("models/1000sess.txt", 1000);
    try expectSessionCount("models/10000sess.txt", 10_000);
    try expectSessionCount("models/10000sess-expected-sarsa.txt", 10_000);
}

test "V: models with more training perform better without learning" {
    var one = try support.evaluateModel("models/1sess.txt", 1000, 10);
    defer one.deinit(support.gpa);
    var ten = try support.evaluateModel("models/10sess.txt", 1000, 10);
    defer ten.deinit(support.gpa);
    var hundred = try support.evaluateModel("models/100sess.txt", 1000, 10);
    defer hundred.deinit(support.gpa);
    var thousand = try support.evaluateModel("models/1000sess.txt", 1000, 10);
    defer thousand.deinit(support.gpa);

    try std.testing.expect(ten.meanLength() > one.meanLength());
    try std.testing.expect(hundred.meanLength() > 2 * ten.meanLength());
    try std.testing.expect(thousand.meanLength() > 2 * hundred.meanLength());
}

test "V: the training command line of the subject saves a model" {
    const path = ".zig-cache/turn-in-10sess.txt";
    defer std.Io.Dir.cwd().deleteFile(support.io, path) catch {};

    const result = try support.runSnake(&.{ "-sessions", "10", "-save", path, "-visual", "off" });
    defer support.free(result);

    try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try std.testing.expect(std.mem.find(u8, result.stdout, "Game over, max length = ") != null);
    try std.testing.expect(std.mem.find(u8, result.stdout, "Save learning state in " ++ path) != null);
    try expectSessionCount(path, 10);
}

test "V: a loaded model is saved unchanged without learning, even over an existing file" {
    const path = ".zig-cache/turn-in-dontlearn.txt";
    defer std.Io.Dir.cwd().deleteFile(support.io, path) catch {};

    for (0..2) |_| {
        const result = try support.runSnake(&.{ "-visual", "off", "-load", "models/100sess.txt", "-sessions", "20", "-dontlearn", "-save", path });
        defer support.free(result);
        try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    }

    const expected: Agent = try .load(support.io, support.gpa, "models/100sess.txt");
    try std.testing.expectEqual(expected, try Agent.load(support.io, support.gpa, path));
}

test "V: the update rule option reaches the saved model" {
    const path = ".zig-cache/turn-in-update.txt";
    defer std.Io.Dir.cwd().deleteFile(support.io, path) catch {};

    const result = try support.runSnake(&.{ "-visual", "off", "-update", "expected-sarsa", "-save", path });
    defer support.free(result);

    const agent: Agent = try .load(support.io, support.gpa, path);
    try std.testing.expectEqual(.@"expected-sarsa", agent.update_rule);
}

test "V: the summary of a seeded run is exact on two board sizes" {
    for ([_]u8{ 10, 12 }) |size| {
        const size_text = try support.gpa.print("{d}", .{size});
        defer support.gpa.free(size_text);
        const result = try support.runSnake(&.{ "-visual", "off", "-seed", "42", "-size", size_text, "-sessions", "50", "-load", "models/1000sess.txt", "-dontlearn" });
        defer support.free(result);

        var statistics = try support.evaluateModel("models/1000sess.txt", 50, size);
        defer statistics.deinit(support.gpa);
        const expected = try support.gpa.print(
            "Load trained model from models/1000sess.txt\n" ++
                "Game over, max length = {d}, max duration = {d}\n" ++
                "Mean length = {d:.1}, sessions reaching length 10 = {d}/50\n",
            .{ statistics.max_length, statistics.max_duration, statistics.meanLength(), statistics.countReaching(10) },
        );
        defer support.gpa.free(expected);

        try std.testing.expectEqualStrings(expected, result.stdout);
    }
}

test "V: a loaded model can play without learning" {
    const result = try support.runSnake(&.{ "-visual", "off", "-load", "models/100sess.txt", "-sessions", "10", "-dontlearn" });
    defer support.free(result);

    try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try std.testing.expect(std.mem.startsWith(u8, result.stdout, "Load trained model from models/100sess.txt\nGame over, max length = "));
}

test "V: the visual command lines of the subject are accepted" {
    const step_by_step = try support.parse(&.{ "-visual", "on", "-load", "models/100sess.txt", "-sessions", "10", "-dontlearn", "-step-by-step" });
    try std.testing.expect(step_by_step.is_visual and step_by_step.is_step_by_step and !step_by_step.is_learning);
    try std.testing.expectEqual(10, step_by_step.session_count);
    try std.testing.expectEqualStrings("models/100sess.txt", step_by_step.maybe_load_path orelse "");

    const continuous = try support.parse(&.{ "-visual", "on", "-load", "models/1000sess.txt" });
    try std.testing.expect(continuous.is_visual and continuous.is_learning and !continuous.is_lobby);
    try std.testing.expectEqual(1, continuous.session_count);
}
