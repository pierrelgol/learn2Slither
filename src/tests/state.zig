const std = @import("std");
const support = @import("support.zig");
const interpreter = @import("../interpreter.zig");
const Board = @import("../Board.zig");
const State = @import("../messages.zig").State;
const at = support.at;

fn expectVision(board: *const Board, expected: []const u8) !void {
    var buffer: [2048]u8 = undefined;
    var writer: std.Io.Writer = .fixed(&buffer);
    try interpreter.look(board).write(&writer);
    try std.testing.expectEqualStrings(expected, writer.buffered());
}

test "IV.2: the vision matches the figure of the subject" {
    const board = support.subjectBoard();

    try expectVision(&board,
        \\          W
        \\          0
        \\          0
        \\          G
        \\          R
        \\          0
        \\          0
        \\          0
        \\W000000000HW
        \\          S
        \\          0
        \\          W
        \\
    );
}

test "IV.2: the state keeps one of four symbols per direction" {
    const board = support.subjectBoard();
    const expected: State = .{ .up = .green_apple, .left = .clear, .down = .danger, .right = .danger };

    try std.testing.expectEqual(expected, interpreter.look(&board).state());
}

test "IV.2: an adjacent red apple is seen and a body hides the apple behind it" {
    var board = support.boardWithSnake(&.{ at(5, 5), at(5, 4), at(4, 4), at(3, 4), at(3, 5) });
    board.set(at(1, 5), .green_apple);
    board.set(at(5, 6), .red_apple);
    board.set(at(5, 8), .green_apple);
    const expected: State = .{ .up = .clear, .left = .danger, .down = .clear, .right = .red_apple };

    try std.testing.expectEqual(expected, interpreter.look(&board).state());
}

test "IV.2: nothing outside the four directions changes the vision or the state" {
    var generator: std.Random.DefaultPrng = .init(1);

    for (0..1000) |_| {
        const board: Board = .init(10, generator.random());
        const head = board.snake()[0];
        var altered_board = board;

        for (0..10) |row| {
            for (0..10) |column| {
                const position = at(@intCast(row), @intCast(column));

                if (position.row != head.row and position.column != head.column) {
                    altered_board.set(position, .red_apple);
                }
            }
        }

        var buffer: [2048]u8 = undefined;
        var writer: std.Io.Writer = .fixed(&buffer);
        try interpreter.look(&board).write(&writer);

        try expectVision(&altered_board, writer.buffered());
        try std.testing.expectEqual(interpreter.look(&board).state(), interpreter.look(&altered_board).state());
    }
}
