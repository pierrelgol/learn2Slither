const std = @import("std");
const Board = @import("Board.zig");
const Config = @import("Config.zig");
const Playback = @import("Playback.zig");

const Self = @This();

const max_session_count = 100_000;

pub const Row = enum {
    model,
    sessions,
    board_size,
    speed,
    learning,
    step_by_step,
    start,

    pub fn label(self: Row) []const u8 {
        return switch (self) {
            .model => "MODEL",
            .sessions => "SESSIONS",
            .board_size => "BOARD SIZE",
            .speed => "SPEED",
            .learning => "LEARNING",
            .step_by_step => "STEP BY STEP",
            .start => "START",
        };
    }
};

const row_count = std.enums.values(Row).len;

config: Config,
model_paths: []const []const u8,
row: Row,
message: []const u8,

pub fn init(config: Config, model_paths: []const []const u8) Self {
    return .{
        .config = config,
        .model_paths = model_paths,
        .row = .model,
        .message = "",
    };
}

pub fn press(self: *Self, key: Playback.Key) bool {
    switch (key) {
        .up => self.row = @fromBackingInt(@intCast((@backingInt(self.row) + row_count - 1) % row_count)),
        .down => self.row = @fromBackingInt(@intCast((@backingInt(self.row) + 1) % row_count)),
        .left => self.decrease(),
        .right => self.increase(),
        .enter => return true,
        .space, .p, .s => {},
    }

    return false;
}

pub fn writeValue(self: *const Self, row: Row, writer: *std.Io.Writer) std.Io.Writer.Error!void {
    switch (row) {
        .model => try writer.writeAll(self.config.maybe_load_path orelse "untrained"),
        .sessions => try writer.print("{d}", .{self.config.session_count}),
        .board_size => try writer.print("{d} x {d}", .{ self.config.board_size, self.config.board_size }),
        .speed => try writer.print("{d} moves/s", .{self.config.steps_per_second}),
        .learning => try writer.writeAll(onOrOff(self.config.is_learning)),
        .step_by_step => try writer.writeAll(onOrOff(self.config.is_step_by_step)),
        .start => try writer.writeAll("press ENTER"),
    }
}

fn increase(self: *Self) void {
    switch (self.row) {
        .model => self.selectModel(self.modelNumber() + 1),
        .sessions => self.config.session_count = @max(self.config.session_count, @min(self.config.session_count *| 10, max_session_count)),
        .board_size => self.config.board_size = @min(self.config.board_size + 1, Board.max_size),
        .speed => self.config.steps_per_second = Playback.faster(self.config.steps_per_second),
        .learning, .step_by_step => self.toggle(),
        .start => {},
    }
}

fn decrease(self: *Self) void {
    switch (self.row) {
        .model => self.selectModel(self.modelNumber() + self.model_paths.len),
        .sessions => self.config.session_count = @max(self.config.session_count / 10, 1),
        .board_size => self.config.board_size = @max(self.config.board_size - 1, Board.min_size),
        .speed => self.config.steps_per_second = Playback.slower(self.config.steps_per_second),
        .learning, .step_by_step => self.toggle(),
        .start => {},
    }
}

fn toggle(self: *Self) void {
    switch (self.row) {
        .learning => self.config.is_learning = !self.config.is_learning,
        .step_by_step => self.config.is_step_by_step = !self.config.is_step_by_step,
        else => unreachable,
    }
}

fn modelNumber(self: *const Self) usize {
    const load_path = self.config.maybe_load_path orelse return 0;

    for (self.model_paths, 1..) |model_path, number| {
        if (std.mem.eql(u8, model_path, load_path)) {
            return number;
        }
    }

    return 0;
}

fn selectModel(self: *Self, number: usize) void {
    const wrapped_number = number % (self.model_paths.len + 1);

    if (wrapped_number == 0) {
        self.config.maybe_load_path = null;
        return;
    }

    self.config.maybe_load_path = self.model_paths[wrapped_number - 1];
}

fn onOrOff(is_on: bool) []const u8 {
    return switch (is_on) {
        true => "on",
        false => "off",
    };
}
