const std = @import("std");
const support = @import("support.zig");
const Lobby = @import("../Lobby.zig");
const Session = @import("../Session.zig");
const Statistics = @import("../Statistics.zig");

test "VI: the best model reaches lengths 15, 20, 25, 30 and 35" {
    var statistics = try support.evaluateModel("models/10000sess.txt", 1000, 10);
    defer statistics.deinit(support.gpa);

    for ([_]usize{ 15, 20, 25, 30, 35 }) |length| {
        try std.testing.expect(statistics.countReaching(length) >= 50);
    }
}

test "VI: the same model plays on every board size" {
    for ([_]u8{ 8, 10, 15, 20, 30 }) |size| {
        var statistics = try support.evaluateModel("models/10000sess.txt", 100, size);
        defer statistics.deinit(support.gpa);

        try std.testing.expect(statistics.countReaching(10) >= 80);
    }
}

test "VI: the board size is an argument" {
    const config = try support.parse(&.{ "-size", "20" });
    try std.testing.expectEqual(20, config.board_size);

    const result = try support.runSnake(&.{ "-visual", "off", "-size", "20", "-load", "models/10000sess.txt", "-dontlearn" });
    defer support.free(result);
    try std.testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
}

test "VI: no argument opens the lobby" {
    const without_arguments = try support.parse(&.{});
    const with_lobby = try support.parse(&.{ "-lobby", "-size", "12" });

    try std.testing.expect(without_arguments.is_lobby);
    try std.testing.expect(with_lobby.is_lobby);
    try std.testing.expectEqual(12, with_lobby.board_size);
}

test "VI: the lobby configures every setting and starts a game" {
    var lobby: Lobby = .init(.default, &.{ "models/a.txt", "models/b.txt" });

    try std.testing.expect(!lobby.press(.right));
    try std.testing.expectEqualStrings("models/a.txt", lobby.config.maybe_load_path orelse "");
    _ = lobby.press(.left);
    _ = lobby.press(.left);
    try std.testing.expectEqualStrings("models/b.txt", lobby.config.maybe_load_path orelse "");
    _ = lobby.press(.right);
    try std.testing.expectEqual(null, lobby.config.maybe_load_path);

    for (0..5) |_| {
        _ = lobby.press(.down);
        _ = lobby.press(.right);
    }

    try std.testing.expectEqual(10, lobby.config.session_count);
    try std.testing.expectEqual(11, lobby.config.board_size);
    try std.testing.expectEqual(16, lobby.config.steps_per_second);
    try std.testing.expect(!lobby.config.is_learning);
    try std.testing.expect(lobby.config.is_step_by_step);

    _ = lobby.press(.down);
    try std.testing.expectEqual(.start, lobby.row);
    try std.testing.expect(lobby.press(.enter));
}

test "VI: every lobby row shows its own value" {
    var lobby: Lobby = .init(.default, &.{});
    lobby.config.is_learning = false;
    lobby.config.is_step_by_step = true;
    const expected = [_][]const u8{ "untrained", "1", "10 x 10", "8 moves/s", "off", "on", "press ENTER" };

    for (std.enums.values(Lobby.Row), expected) |row, value| {
        var buffer: [64]u8 = undefined;
        var writer: std.Io.Writer = .fixed(&buffer);
        try lobby.writeValue(row, &writer);
        try std.testing.expectEqualStrings(value, writer.buffered());
    }

    _ = lobby.press(.up);
    try std.testing.expectEqual(.start, lobby.row);
}

test "VI: lobby settings stay within their limits" {
    var lobby: Lobby = .init(.default, &.{});

    for (std.enums.values(Lobby.Row)) |row| {
        lobby.row = row;

        for (0..50) |_| {
            _ = lobby.press(.right);
        }

        const at_maximum = lobby.config;

        for (0..50) |_| {
            _ = lobby.press(.left);
        }

        switch (row) {
            .sessions => {
                try std.testing.expectEqual(100_000, at_maximum.session_count);
                try std.testing.expectEqual(1, lobby.config.session_count);
            },
            .board_size => {
                try std.testing.expectEqual(40, at_maximum.board_size);
                try std.testing.expectEqual(5, lobby.config.board_size);
            },
            .speed => {
                try std.testing.expectEqual(60, at_maximum.steps_per_second);
                try std.testing.expectEqual(1, lobby.config.steps_per_second);
            },
            .model, .learning, .step_by_step, .start => {},
        }
    }

    lobby.config.session_count = 200_000;
    lobby.row = .sessions;
    _ = lobby.press(.right);
    try std.testing.expectEqual(200_000, lobby.config.session_count);
}

test "VI: the results count every session" {
    var statistics: Statistics = .empty;
    defer statistics.deinit(support.gpa);
    try std.testing.expectEqual(0, statistics.meanLength());

    var session: Session = .init(support.subjectBoard());

    for ([_][2]usize{ .{ 4, 90 }, .{ 20, 60 }, .{ 10, 30 } }) |result| {
        session.max_length = result[0];
        session.duration = result[1];
        try statistics.record(support.gpa, &session);
    }

    try std.testing.expectEqual(20, statistics.max_length);
    try std.testing.expectEqual(90, statistics.max_duration);
    try std.testing.expectApproxEqAbs(34.0 / 3.0, statistics.meanLength(), 1e-9);
    try std.testing.expectEqual(2, statistics.countReaching(10));
}

test "VI: a session that turns in circles is stopped" {
    var generator: std.Random.DefaultPrng = .init(1);
    var session: Session = .init(support.subjectBoard());
    session.hunger = session.hungerLimit() - 1;

    var agent = support.agentGoingUp();
    session.step(&agent, generator.random());

    try std.testing.expectEqual(.stalled, session.maybe_ending);
}
