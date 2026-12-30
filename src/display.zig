const std = @import("std");
const raylib = @import("raylib");
const Agent = @import("Agent.zig");
const Board = @import("Board.zig");
const Lobby = @import("Lobby.zig");
const Playback = @import("Playback.zig");
const Session = @import("Session.zig");
const Statistics = @import("Statistics.zig");
const Action = @import("messages.zig").Action;

const window_width = 1080;
const window_height = 720;
const frames_per_second = 60;
const board_pixels = 640;
const board_origin = 40;
const panel_x = 720;
const panel_width = 320;
const milestones = [_]usize{ 10, 15, 20, 25, 30, 35 };

pub const green_apple_color = rgb(0x3ddc84);
pub const red_apple_color = rgb(0xff4d5e);
pub const snake_color = rgb(0x3d8bff);
pub const head_color = rgb(0x9cc7ff);

const background_color = rgb(0x0d1017);
const panel_color = rgb(0x161b26);
const cell_color = rgb(0x1b2130);
const seen_cell_color = rgb(0x2b3550);
const text_color = rgb(0xe8ecf4);
const muted_color = rgb(0x8590a8);

pub fn open() error{WindowUnavailable}!void {
    raylib.SetTraceLogLevel(raylib.LOG_WARNING);
    raylib.SetConfigFlags(raylib.FLAG_MSAA_4X_HINT);
    raylib.InitWindow(window_width, window_height, "Learn2Slither");

    if (!raylib.IsWindowReady()) {
        return error.WindowUnavailable;
    }

    raylib.SetTargetFPS(frames_per_second);
}

pub fn close() void {
    raylib.CloseWindow();
}

pub fn isCloseRequested() bool {
    return raylib.WindowShouldClose();
}

pub fn frameSeconds() f32 {
    return raylib.GetFrameTime();
}

pub fn pressedKey() ?Playback.Key {
    return switch (raylib.GetKeyPressed()) {
        raylib.KEY_UP => .up,
        raylib.KEY_DOWN => .down,
        raylib.KEY_LEFT => .left,
        raylib.KEY_RIGHT => .right,
        raylib.KEY_ENTER => .enter,
        raylib.KEY_SPACE => .space,
        raylib.KEY_P => .p,
        raylib.KEY_S => .s,
        else => null,
    };
}

pub fn drawLobby(lobby: *const Lobby) void {
    beginFrame();
    defer raylib.EndDrawing();

    drawText("LEARN2SLITHER", .{}, 140, 70, 70, text_color);
    drawText("A snake that learns from what it sees", .{}, 144, 150, 20, muted_color);

    for (std.enums.values(Lobby.Row), 0..) |row, index| {
        const y = 210 + 58 * @as(c_int, @intCast(index));
        const is_selected = row == lobby.row;

        drawCard(140, y, 800, 48, pick(is_selected, seen_cell_color, panel_color));
        drawText("{s}", .{row.label()}, 164, y + 14, 20, pick(is_selected, text_color, muted_color));

        var buffer: [256]u8 = undefined;
        var writer: std.Io.Writer = .fixed(&buffer);
        lobby.writeValue(row, &writer) catch {};
        drawText("{s}", .{writer.buffered()}, 480, y + 14, 20, pick(is_selected, green_apple_color, text_color));
    }

    drawText("{s}", .{lobby.message}, 144, 632, 20, red_apple_color);
    drawText("UP/DOWN select   LEFT/RIGHT change   ENTER start   ESC quit", .{}, 144, 670, 20, muted_color);
}

pub fn drawSession(
    session: *const Session,
    agent: *const Agent,
    playback: *const Playback,
    statistics: *const Statistics,
    session_count: u32,
) void {
    beginFrame();
    defer raylib.EndDrawing();

    drawBoard(session);
    drawCard(panel_x, board_origin, panel_width, board_pixels, panel_color);
    drawStat("SESSION", "{d} / {d}", .{ statistics.lengths.items.len + 1, session_count }, 0);
    drawStat("LENGTH", "{d}", .{session.board.length}, 1);
    drawStat("DURATION", "{d}", .{session.duration}, 2);
    drawStat("BEST LENGTH", "{d}", .{@max(statistics.max_length, session.max_length)}, 3);
    drawStat("EXPLORATION", "{d:.1} %", .{agent.explorationRate() * 100}, 4);

    if (playback.is_step_by_step) {
        drawStat("SPEED", "step by step", .{}, 5);
    } else {
        drawStat("SPEED", "{d} moves/s", .{playback.steps_per_second}, 5);
    }

    drawQValues(session, agent);
    drawText("SPACE next step   P step mode", .{}, panel_x + 20, 622, 10, muted_color);
    drawText("UP/DOWN speed   S save   ESC quit", .{}, panel_x + 20, 642, 10, muted_color);
}

pub fn drawResults(statistics: *const Statistics) void {
    beginFrame();
    defer raylib.EndDrawing();

    drawText("RESULTS", .{}, 60, 50, 50, text_color);
    drawText("max length {d}     mean length {d:.1}     max duration {d}", .{
        statistics.max_length,
        statistics.meanLength(),
        statistics.max_duration,
    }, 60, 115, 20, green_apple_color);

    drawChart(statistics);

    for (milestones, 0..) |milestone, index| {
        const x = 60 + 162 * @as(c_int, @intCast(index));
        const count = statistics.countReaching(milestone);

        drawCard(x, 550, 150, 90, panel_color);
        drawText("length {d}+", .{milestone}, x + 16, 566, 20, muted_color);
        drawText("{d} / {d}", .{ count, statistics.lengths.items.len }, x + 16, 600, 20, pick(count > 0, green_apple_color, muted_color));
    }

    drawText("ENTER continue   ESC quit", .{}, 60, 670, 20, muted_color);
}

pub fn cellCenter(size: u8, position: Board.Position) raylib.Vector2 {
    const pixels = cellPixels(size);

    return .{
        .x = board_origin + pixels * (@as(f32, @floatFromInt(position.column)) + 0.5),
        .y = board_origin + pixels * (@as(f32, @floatFromInt(position.row)) + 0.5),
    };
}

fn drawBoard(session: *const Session) void {
    const board = &session.board;

    for (0..board.size) |row| {
        for (0..board.size) |column| {
            const position: Board.Position = .{ .row = @intCast(row), .column = @intCast(column) };
            drawCell(board, position, cell_color);
        }
    }

    for (std.enums.values(Action)) |action| {
        const visible = session.vision.rays.getPtrConst(action).visible();
        var position = board.snake()[0];

        for (visible[0 .. visible.len - 1]) |_| {
            position = position.neighbor(action);
            drawCell(board, position, seen_cell_color);
        }
    }

    for (0..board.size) |row| {
        for (0..board.size) |column| {
            const position: Board.Position = .{ .row = @intCast(row), .column = @intCast(column) };

            switch (board.at(position)) {
                .green_apple => drawApple(board, position, green_apple_color),
                .red_apple => drawApple(board, position, red_apple_color),
                .wall, .head, .body, .empty => {},
            }
        }
    }

    drawSnake(board);
}

fn drawSnake(board: *const Board) void {
    const pixels = cellPixels(board.size);
    const segments = board.snake();
    var index = segments.len;

    while (index > 1) {
        index -= 1;
        const center = cellCenter(board.size, segments[index]);
        const next_center = cellCenter(board.size, segments[index - 1]);

        raylib.DrawLineEx(center, next_center, pixels * 0.7, snake_color);
        raylib.DrawCircleV(center, pixels * 0.35, snake_color);
    }

    const head_center = cellCenter(board.size, segments[0]);
    raylib.DrawCircleV(head_center, pixels * 0.42, head_color);
    raylib.DrawCircleV(.{ .x = head_center.x - pixels * 0.15, .y = head_center.y - pixels * 0.08 }, pixels * 0.07, background_color);
    raylib.DrawCircleV(.{ .x = head_center.x + pixels * 0.15, .y = head_center.y - pixels * 0.08 }, pixels * 0.07, background_color);
}

fn drawApple(board: *const Board, position: Board.Position, color: raylib.Color) void {
    const pulse: f32 = @floatCast(@sin(raylib.GetTime() * 4));
    const center = cellCenter(board.size, position);
    const pixels = cellPixels(board.size);

    raylib.DrawCircleV(center, pixels * (0.44 + 0.04 * pulse), raylib.Fade(color, 0.25));
    raylib.DrawCircleV(center, pixels * 0.3, color);
}

fn drawCell(board: *const Board, position: Board.Position, color: raylib.Color) void {
    const center = cellCenter(board.size, position);
    const side = cellPixels(board.size) * 0.94;

    raylib.DrawRectangleRounded(.{
        .x = center.x - side / 2,
        .y = center.y - side / 2,
        .width = side,
        .height = side,
    }, 0.2, 4, color);
}

fn drawQValues(session: *const Session, agent: *const Agent) void {
    const q_values = agent.qValues(session.vision.state());
    const best_value = std.mem.max(f32, q_values);

    drawText("Q-VALUES OF WHAT THE SNAKE SEES", .{}, panel_x + 20, 396, 10, muted_color);

    for (std.enums.values(Action), q_values, 0..) |action, q_value, index| {
        const y = 424 + 44 * @as(c_int, @intCast(index));
        const color = pick(q_value == best_value, green_apple_color, text_color);

        drawCard(panel_x + 20, y, panel_width - 40, 36, cell_color);
        drawText("{t}", .{action}, panel_x + 34, y + 9, 20, color);
        drawText("{d:.1}", .{q_value}, panel_x + 200, y + 9, 20, color);
    }
}

fn drawChart(statistics: *const Statistics) void {
    const chart_left = 60;
    const chart_bottom = 510;
    const chart_width = 960;
    const chart_height = 320;
    const lengths = statistics.lengths.items;
    const bar_count = @min(lengths.len, chart_width / 4);

    drawCard(chart_left, chart_bottom - chart_height - 20, chart_width, chart_height + 40, panel_color);

    for (0..bar_count) |bar| {
        const first = bar * lengths.len / bar_count;
        const last = (bar + 1) * lengths.len / bar_count;
        var total_length: usize = 0;

        for (lengths[first..last]) |length| {
            total_length += length;
        }

        const mean_length = @as(f32, @floatFromInt(total_length)) / @as(f32, @floatFromInt(last - first));
        const height = chart_height * mean_length / @as(f32, @floatFromInt(@max(statistics.max_length, 1)));
        const slot = @as(f32, chart_width - 40) / @as(f32, @floatFromInt(bar_count));

        raylib.DrawRectangleRec(.{
            .x = chart_left + 20 + slot * @as(f32, @floatFromInt(bar)),
            .y = chart_bottom - height,
            .width = @max(slot * 0.8, 1),
            .height = height,
        }, snake_color);
    }

    drawText("LENGTH PER SESSION", .{}, chart_left + 20, 176, 10, muted_color);
}

fn drawStat(label: []const u8, comptime format: []const u8, values: anytype, index: c_int) void {
    const y = board_origin + 20 + 54 * index;

    drawText("{s}", .{label}, panel_x + 20, y, 10, muted_color);
    drawText(format, values, panel_x + 20, y + 16, 20, text_color);
}

fn drawText(comptime format: []const u8, values: anytype, x: c_int, y: c_int, size: c_int, color: raylib.Color) void {
    var buffer: [256]u8 = undefined;
    const text = std.mem.printSentinel(&buffer, format, values, 0) catch return;
    raylib.DrawText(text.ptr, x, y, size, color);
}

fn drawCard(x: c_int, y: c_int, width: c_int, height: c_int, color: raylib.Color) void {
    raylib.DrawRectangleRounded(.{
        .x = @floatFromInt(x),
        .y = @floatFromInt(y),
        .width = @floatFromInt(width),
        .height = @floatFromInt(height),
    }, 0.1, 6, color);
}

fn beginFrame() void {
    raylib.BeginDrawing();
    raylib.ClearBackground(background_color);
}

fn cellPixels(size: u8) f32 {
    return board_pixels / @as(f32, @floatFromInt(size));
}

fn pick(is_first: bool, first: raylib.Color, second: raylib.Color) raylib.Color {
    return switch (is_first) {
        true => first,
        false => second,
    };
}

fn rgb(hex: u24) raylib.Color {
    return .{
        .r = @truncate(hex >> 16),
        .g = @truncate(hex >> 8),
        .b = @truncate(hex),
        .a = 255,
    };
}
