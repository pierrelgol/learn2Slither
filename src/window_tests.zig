const std = @import("std");
const raylib = @import("raylib");
const display = @import("display.zig");
const support = @import("tests/support.zig");
const App = @import("App.zig");
const Board = @import("Board.zig");
const Lobby = @import("Lobby.zig");
const Playback = @import("Playback.zig");
const Session = @import("Session.zig");
const Statistics = @import("Statistics.zig");

fn openHiddenWindow() !void {
    raylib.SetConfigFlags(raylib.FLAG_WINDOW_HIDDEN);
    try display.open();
}

fn capture(comptime draw: anytype, arguments: anytype) raylib.Image {
    for (0..3) |_| {
        @call(.auto, draw, arguments);
    }

    return raylib.LoadImageFromScreen();
}

fn expectColor(image: raylib.Image, x: f32, y: f32, expected: raylib.Color) !void {
    const scale = @divExact(image.width, raylib.GetScreenWidth());
    const actual = raylib.GetImageColor(image, @as(c_int, @intFromFloat(x)) * scale, @as(c_int, @intFromFloat(y)) * scale);
    try std.testing.expectEqual(expected, actual);
}

fn expectCell(image: raylib.Image, board: *const Board, position: Board.Position, expected: raylib.Color) !void {
    const center = display.cellCenter(board.size, position);
    try expectColor(image, center.x, center.y, expected);
}

test "IV.1: the window shows green apples, the red apple and a blue snake, move after move" {
    try openHiddenWindow();
    defer display.close();

    var generator: std.Random.DefaultPrng = .init(1);
    var agent = support.agentGoingUp();
    const playback: Playback = .init(&.default);
    const statistics: Statistics = .empty;
    var session: Session = .init(support.subjectBoard());

    const before = capture(display.drawSession, .{ &session, &agent, &playback, &statistics, 1 });
    defer raylib.UnloadImage(before);
    try expectCell(before, &session.board, support.at(2, 9), display.green_apple_color);
    try expectCell(before, &session.board, support.at(3, 6), display.green_apple_color);
    try expectCell(before, &session.board, support.at(3, 9), display.red_apple_color);
    try expectCell(before, &session.board, support.at(7, 9), display.head_color);
    try expectCell(before, &session.board, support.at(8, 8), display.snake_color);

    session.step(&agent, generator.random());
    const after = capture(display.drawSession, .{ &session, &agent, &playback, &statistics, 1 });
    defer raylib.UnloadImage(after);
    try expectCell(after, &session.board, support.at(6, 9), display.head_color);
    try expectCell(after, &session.board, support.at(7, 9), display.snake_color);
}

test "IV.3: a watched session prints each vision and action until the game is over" {
    try openHiddenWindow();
    defer display.close();

    var generator: std.Random.DefaultPrng = .init(1);
    var output: std.Io.Writer.Allocating = .init(support.gpa);
    defer output.deinit();
    const app: App = .{
        .io = support.io,
        .gpa = support.gpa,
        .arena = support.gpa,
        .random = generator.random(),
        .output = &output.writer,
    };
    var agent = support.agentGoingUp();
    var playback: Playback = .init(&.default);
    playback.steps_per_second = 60;
    const statistics: Statistics = .empty;
    var board = support.subjectBoard();
    board.set(support.at(2, 9), .empty);
    board.set(support.at(3, 9), .empty);
    var session: Session = .init(board);

    try app.watchSession(&session, &agent, &playback, &statistics, .default);

    try std.testing.expectEqual(.hit_wall, session.maybe_ending);
    try std.testing.expectEqual(8, std.mem.count(u8, output.written(), "\nUP\n"));
    try std.testing.expectEqual(8, std.mem.countScalar(u8, output.written(), 'H'));
    try std.testing.expect(std.mem.endsWith(u8, output.written(), "Session 1/1: hit a wall, max length = 3, duration = 8\n\n"));
}

test "VI: the lobby and the results are drawn" {
    try openHiddenWindow();
    defer display.close();

    const lobby: Lobby = .init(.default, &.{});
    var statistics: Statistics = .empty;
    defer statistics.deinit(support.gpa);
    const session: Session = .init(support.subjectBoard());
    try statistics.record(support.gpa, &session);

    const lobby_image = capture(display.drawLobby, .{&lobby});
    defer raylib.UnloadImage(lobby_image);

    const results_image = capture(display.drawResults, .{&statistics});
    defer raylib.UnloadImage(results_image);
    try expectColor(results_image, 500, 400, display.snake_color);
    try std.testing.expect(raylib.GetImageColor(lobby_image, 500, 400).b != display.snake_color.b);
}
