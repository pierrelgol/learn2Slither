const std = @import("std");
const support = @import("support.zig");
const Agent = @import("../Agent.zig");
const App = @import("../App.zig");
const Board = @import("../Board.zig");

fn expectCleanFailure(arguments: []const []const u8, message: []const u8) !void {
    const result = try support.runSnake(arguments);
    defer support.free(result);

    try std.testing.expectEqual(std.process.Child.Term{ .exited = 1 }, result.term);
    try std.testing.expect(std.mem.find(u8, result.stderr, message) != null);
}

fn serpentineBoard(first_index: usize) Board {
    var board: Board = .empty(5);

    for (first_index..25) |index| {
        const row: i8 = @intCast(index / 5);
        const offset: i8 = @intCast(index % 5);
        const column = switch (@mod(row, 2)) {
            0 => offset,
            else => 4 - offset,
        };
        board.appendSegment(support.at(row, column));
    }

    return board;
}

test "III: invalid arguments end with a message and exit code 1" {
    try expectCleanFailure(&.{"-unknown"}, "unknown option '-unknown'");
    try expectCleanFailure(&.{"-sessions"}, "-sessions needs a value");
    try expectCleanFailure(&.{ "-sessions", "0" }, "-sessions needs a number");
    try expectCleanFailure(&.{ "-sessions", "abc" }, "-sessions needs a number");
    try expectCleanFailure(&.{ "-size", "4" }, "-size needs a number from 5 to 40");
    try expectCleanFailure(&.{ "-size", "41" }, "-size needs a number from 5 to 40");
    try expectCleanFailure(&.{ "-speed", "61" }, "-speed needs a number from 1 to 60");
    try expectCleanFailure(&.{ "-visual", "maybe" }, "-visual does not accept 'maybe'");
    try expectCleanFailure(&.{ "-visual", "off", "-step-by-step" }, "need -visual on");
    try expectCleanFailure(&.{ "-visual", "off", "-lobby" }, "need -visual on");
    try expectCleanFailure(&.{ "-dontlearn", "-update", "q-learning" }, "-update has no effect");
}

test "III: missing, invalid or unwritable model files end with a message and exit code 1" {
    try expectCleanFailure(&.{ "-visual", "off", "-load", "models/missing.txt" }, "file not found");
    try expectCleanFailure(&.{ "-visual", "off", "-load", "README.md" }, "not a learn2slither model");
    try expectCleanFailure(&.{ "-visual", "off", "-load", "models" }, "this path is a directory");
    try expectCleanFailure(&.{ "-visual", "off", "-save", "README.md/model.txt" }, "a parent of this path is not a directory");
}

test "III: a bad save path is reported before the training starts" {
    const result = try support.runSnake(&.{ "-visual", "off", "-sessions", "4000000000", "-save", "models" });
    defer support.free(result);

    try std.testing.expectEqual(std.process.Child.Term{ .exited = 1 }, result.term);
    try std.testing.expectEqualStrings("", result.stdout);
}

test "III: checking the save path keeps an existing model" {
    var generator: std.Random.DefaultPrng = .init(1);
    var output: std.Io.Writer.Discarding = .init(&.{});
    const app: App = .{
        .io = support.io,
        .gpa = support.gpa,
        .arena = support.gpa,
        .random = generator.random(),
        .output = &output.writer,
    };
    const path = ".zig-cache/existing-model.txt";
    defer std.Io.Dir.cwd().deleteFile(support.io, path) catch {};
    const agent = support.agentGoingUp();
    try agent.save(support.io, path);

    try app.checkWritable(path);

    try std.testing.expectEqual(agent, try Agent.load(support.io, support.gpa, path));
}

test "III: checking the save path creates no model and finds a read-only directory" {
    var generator: std.Random.DefaultPrng = .init(1);
    var output: std.Io.Writer.Discarding = .init(&.{});
    const app: App = .{
        .io = support.io,
        .gpa = support.gpa,
        .arena = support.gpa,
        .random = generator.random(),
        .output = &output.writer,
    };
    var directory = std.testing.tmpDir(.{ .iterate = true });
    defer directory.cleanup();
    var path_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const directory_length = try directory.dir.realPath(support.io, &path_buffer);
    const path = try support.gpa.print("{s}/model.txt", .{path_buffer[0..directory_length]});
    defer support.gpa.free(path);

    try std.testing.expectError(error.FileNotFound, app.checkWritable(""));
    try app.checkWritable(path);
    try std.testing.expectError(error.FileNotFound, Agent.load(support.io, support.gpa, path));

    try support.agentGoingUp().save(support.io, path);
    try directory.dir.setPermissions(support.io, .fromMode(0o555));
    defer directory.dir.setPermissions(support.io, .fromMode(0o755)) catch {};
    try std.testing.expectError(error.AccessDenied, app.checkWritable(path));
}

test "III: -help prints the options" {
    const result = try support.runSnake(&.{"-help"});
    defer support.free(result);

    try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try std.testing.expect(std.mem.startsWith(u8, result.stdout, "Usage: ./snake"));
}

test "III: random play never crashes on any board size" {
    var generator: std.Random.DefaultPrng = .init(1);

    for (Board.min_size..Board.max_size + 1) |size| {
        var agent: Agent = .untrained;
        var statistics = try support.play(&agent, 50, @intCast(size), generator.random());
        defer statistics.deinit(support.gpa);

        try std.testing.expectEqual(50, statistics.lengths.items.len);
    }
}

test "III: a full board leaves no room for a new apple and does not crash" {
    var generator: std.Random.DefaultPrng = .init(1);
    var board = serpentineBoard(0);

    try std.testing.expectEqual(25, board.length);
    try std.testing.expectEqual(.hit_wall, board.move(.up, generator.random()));
    try std.testing.expectEqual(.hit_itself, board.move(.right, generator.random()));
}

test "III: eating the apple in the last free cell fills the board" {
    var generator: std.Random.DefaultPrng = .init(1);
    var board = serpentineBoard(1);
    board.set(support.at(0, 0), .green_apple);

    try std.testing.expectEqual(.ate_green_apple, board.move(.left, generator.random()));
    try std.testing.expectEqual(25, board.length);
    try std.testing.expectEqual(0, support.count(&board, .green_apple));
}
