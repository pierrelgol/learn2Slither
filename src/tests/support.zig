const std = @import("std");
const options = @import("options");
const Agent = @import("../Agent.zig");
const Board = @import("../Board.zig");
const Config = @import("../Config.zig");
const Session = @import("../Session.zig");
const Statistics = @import("../Statistics.zig");

pub const io = std.testing.io;
pub const gpa = std.testing.allocator;

pub fn at(row: i8, column: i8) Board.Position {
    return .{ .row = row, .column = column };
}

pub fn boardWithSnake(segments: []const Board.Position) Board {
    var board: Board = .empty(10);

    for (segments) |segment| {
        board.appendSegment(segment);
    }

    return board;
}

pub fn subjectBoard() Board {
    var board = boardWithSnake(&.{ at(7, 9), at(8, 9), at(8, 8) });
    board.set(at(2, 9), .green_apple);
    board.set(at(3, 9), .red_apple);
    board.set(at(3, 6), .green_apple);
    return board;
}

pub fn agentGoingUp() Agent {
    var agent: Agent = .untrained;
    agent.session_count = std.math.maxInt(u32);
    agent.q_table = @splat(.{ 1, 0, 0, 0 });
    return agent;
}

pub fn count(board: *const Board, cell: Board.Cell) usize {
    const cell_count = @as(usize, board.size) * board.size;
    return std.mem.countScalar(Board.Cell, board.cells[0..cell_count], cell);
}

pub fn parse(arguments: []const []const u8) Config.ParseError!Config {
    var buffer: [256]u8 = undefined;
    var errors: std.Io.Writer.Discarding = .init(&buffer);
    return Config.parse(arguments, &errors.writer);
}

pub fn runSnake(arguments: []const []const u8) !std.process.RunResult {
    var command: std.ArrayList([]const u8) = .empty;
    defer command.deinit(gpa);

    try command.append(gpa, options.snake_path);
    try command.appendSlice(gpa, arguments);
    return std.process.run(gpa, io, .{ .argv = command.items });
}

pub fn free(result: std.process.RunResult) void {
    gpa.free(result.stdout);
    gpa.free(result.stderr);
}

pub fn play(agent: *Agent, session_count: usize, size: u8, random: std.Random) !Statistics {
    var statistics: Statistics = .empty;
    errdefer statistics.deinit(gpa);

    for (0..session_count) |_| {
        var session: Session = .init(.init(size, random));

        while (session.maybe_ending == null) {
            session.step(agent, random);
        }

        try statistics.record(gpa, &session);
        agent.finishSession();
    }

    return statistics;
}

pub fn evaluateModel(path: []const u8, session_count: usize, size: u8) !Statistics {
    var generator: std.Random.DefaultPrng = .init(42);
    var agent: Agent = try .load(io, gpa, path);
    agent.is_learning = false;
    return play(&agent, session_count, size, generator.random());
}
