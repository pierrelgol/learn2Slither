const std = @import("std");
const support = @import("support.zig");
const Board = @import("../Board.zig");
const Playback = @import("../Playback.zig");
const Session = @import("../Session.zig");
const at = support.at;

test "IV.1: the default board is 10 by 10" {
    const config = try support.parse(&.{ "-visual", "off" });
    const board: Board = .empty(config.board_size);

    try std.testing.expectEqual(10, board.size);
    try std.testing.expectEqual(.empty, board.at(at(9, 9)));
    try std.testing.expectEqual(.wall, board.at(at(10, 9)));
    try std.testing.expectEqual(.wall, board.at(at(9, 10)));
    try std.testing.expectEqual(.wall, board.at(at(-1, 0)));
    try std.testing.expectEqual(.wall, board.at(at(0, -1)));
}

test "IV.1: a new board has two green apples, one red apple and a contiguous snake of 3" {
    var generator: std.Random.DefaultPrng = .init(1);

    for (0..1000) |_| {
        const board: Board = .init(10, generator.random());

        try std.testing.expectEqual(2, support.count(&board, .green_apple));
        try std.testing.expectEqual(1, support.count(&board, .red_apple));
        try std.testing.expectEqual(1, support.count(&board, .head));
        try std.testing.expectEqual(2, support.count(&board, .body));
        try std.testing.expectEqual(3, board.length);

        for (board.snake()[0..2], board.snake()[1..3]) |segment, next_segment| {
            const distance = @abs(segment.row - next_segment.row) + @abs(segment.column - next_segment.column);
            try std.testing.expectEqual(1, distance);
        }
    }
}

test "IV.1: snakes and apples can start in every cell" {
    var generator: std.Random.DefaultPrng = .init(1);
    var heads: [100]bool = @splat(false);
    var green_apples: [100]bool = @splat(false);
    var red_apples: [100]bool = @splat(false);

    for (0..5000) |_| {
        const board: Board = .init(10, generator.random());

        for (board.cells[0..100], 0..) |cell, index| {
            switch (cell) {
                .head => heads[index] = true,
                .green_apple => green_apples[index] = true,
                .red_apple => red_apples[index] = true,
                .wall, .body, .empty => {},
            }
        }
    }

    for (heads, green_apples, red_apples) |has_head, has_green_apple, has_red_apple| {
        try std.testing.expect(has_head and has_green_apple and has_red_apple);
    }
}

test "IV.1: hitting any of the four walls is game over" {
    var generator: std.Random.DefaultPrng = .init(1);
    const random = generator.random();

    var top_left = support.boardWithSnake(&.{ at(0, 0), at(1, 1) });
    try std.testing.expectEqual(.hit_wall, top_left.move(.up, random));
    try std.testing.expectEqual(.hit_wall, top_left.move(.left, random));

    var bottom_right = support.boardWithSnake(&.{ at(9, 9), at(8, 8) });
    try std.testing.expectEqual(.hit_wall, bottom_right.move(.down, random));
    try std.testing.expectEqual(.hit_wall, bottom_right.move(.right, random));
}

test "IV.1: hitting its own body or tail tip is game over" {
    var generator: std.Random.DefaultPrng = .init(1);
    var board = support.boardWithSnake(&.{ at(5, 5), at(5, 6), at(6, 6), at(6, 5) });

    try std.testing.expectEqual(.hit_itself, board.move(.right, generator.random()));
    try std.testing.expectEqual(.hit_itself, board.move(.down, generator.random()));
}

test "IV.1: moving to an empty cell keeps the length and drags the tail" {
    var generator: std.Random.DefaultPrng = .init(1);
    var board = support.subjectBoard();

    try std.testing.expectEqual(.moved, board.move(.up, generator.random()));
    try std.testing.expectEqualSlices(Board.Position, &.{ at(6, 9), at(7, 9), at(8, 9) }, board.snake());
    try std.testing.expectEqual(.empty, board.at(at(8, 8)));
}

test "IV.1: a green apple adds one cell and is replaced" {
    var generator: std.Random.DefaultPrng = .init(1);
    var board = support.subjectBoard();
    board.set(at(6, 9), .green_apple);
    board.set(at(3, 6), .empty);

    try std.testing.expectEqual(.ate_green_apple, board.move(.up, generator.random()));
    try std.testing.expectEqual(4, board.length);
    try std.testing.expectEqual(2, support.count(&board, .green_apple));
}

test "IV.1: a red apple removes one cell and is replaced" {
    var generator: std.Random.DefaultPrng = .init(1);
    var board = support.subjectBoard();
    board.set(at(6, 9), .red_apple);
    board.set(at(3, 9), .empty);

    try std.testing.expectEqual(.ate_red_apple, board.move(.up, generator.random()));
    try std.testing.expectEqual(2, board.length);
    try std.testing.expectEqual(1, support.count(&board, .body));
    try std.testing.expectEqual(1, support.count(&board, .red_apple));
}

test "IV.1: a red apple eaten at length 1 is game over" {
    var generator: std.Random.DefaultPrng = .init(1);
    var board = support.boardWithSnake(&.{at(5, 5)});
    board.set(at(4, 5), .red_apple);

    try std.testing.expectEqual(.length_dropped_to_zero, board.move(.up, generator.random()));
    try std.testing.expectEqual(0, board.length);
}

test "IV.1: a game over ends the session" {
    var generator: std.Random.DefaultPrng = .init(1);
    var agent = support.agentGoingUp();

    var wall_session: Session = .init(support.boardWithSnake(&.{ at(0, 5), at(1, 5) }));
    wall_session.step(&agent, generator.random());
    try std.testing.expectEqual(.hit_wall, wall_session.maybe_ending);

    var body_session: Session = .init(support.boardWithSnake(&.{ at(5, 5), at(4, 5) }));
    body_session.step(&agent, generator.random());
    try std.testing.expectEqual(.hit_itself, body_session.maybe_ending);

    var board = support.boardWithSnake(&.{at(5, 5)});
    board.set(at(4, 5), .red_apple);
    var red_apple_session: Session = .init(board);
    red_apple_session.step(&agent, generator.random());
    try std.testing.expectEqual(.length_dropped_to_zero, red_apple_session.maybe_ending);
}

test "IV.1: the command line defines the number of sessions" {
    const result = try support.runSnake(&.{ "-visual", "off", "-sessions", "37" });
    defer support.free(result);

    try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try std.testing.expect(std.mem.find(u8, result.stdout, "/37\n") != null);
}

test "IV.1: the display speed is configurable and readable by default" {
    const default_config = try support.parse(&.{ "-visual", "on" });
    const slow_config = try support.parse(&.{ "-speed", "2" });
    try std.testing.expectEqual(8, default_config.steps_per_second);
    try std.testing.expectEqual(2, slow_config.steps_per_second);

    var playback: Playback = .init(&slow_config);
    try std.testing.expect(!playback.shouldStep(0.25));
    try std.testing.expect(playback.shouldStep(0.25));
    try std.testing.expect(!playback.shouldStep(0.25));

    playback.press(.up);
    try std.testing.expectEqual(4, playback.steps_per_second);
    playback.press(.down);
    playback.press(.down);
    playback.press(.down);
    try std.testing.expectEqual(1, playback.steps_per_second);
}

test "IV.1: step by step waits for one key press per move" {
    const config = try support.parse(&.{"-step-by-step"});
    var playback: Playback = .init(&config);

    try std.testing.expect(!playback.shouldStep(1000));
    playback.press(.space);
    try std.testing.expect(playback.shouldStep(0));
    try std.testing.expect(!playback.shouldStep(1000));

    playback.press(.p);
    try std.testing.expect(playback.shouldStep(1000));
    playback.press(.space);
    playback.press(.p);
    try std.testing.expect(!playback.shouldStep(1000));

    playback.press(.space);
    playback.press(.p);
    _ = playback.shouldStep(0);
    playback.press(.p);
    try std.testing.expect(!playback.shouldStep(1000));
}

test "IV.1: a slow frame does not cause a burst of moves" {
    var playback: Playback = .init(&.default);

    try std.testing.expect(playback.shouldStep(5));
    try std.testing.expect(playback.shouldStep(0));
    try std.testing.expect(!playback.shouldStep(0));
}

test "IV.1: a session tracks duration, best length and hunger" {
    var generator: std.Random.DefaultPrng = .init(1);
    var agent = support.agentGoingUp();
    var board = support.boardWithSnake(&.{ at(8, 5), at(9, 5) });
    board.set(at(7, 5), .green_apple);
    board.set(at(6, 5), .red_apple);
    var session: Session = .init(board);
    session.hunger = 100;

    session.step(&agent, generator.random());
    try std.testing.expectEqual(0, session.hunger);

    session.step(&agent, generator.random());
    try std.testing.expectEqual(2, session.duration);
    try std.testing.expectEqual(2, session.board.length);
    try std.testing.expectEqual(3, session.max_length);
}
