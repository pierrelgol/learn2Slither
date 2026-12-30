const std = @import("std");
const Agent = @import("Agent.zig");
const Board = @import("Board.zig");
const Playback = @import("Playback.zig");

const Self = @This();

pub const usage =
    \\Usage: ./snake [options]        (no option opens the lobby)
    \\
    \\  -sessions N         number of sessions to run (default 1)
    \\  -load PATH          start from a saved model
    \\  -save PATH          save the model when the sessions end
    \\  -visual on|off      window and terminal output (default on)
    \\  -dontlearn          play without exploring or updating the model
    \\  -step-by-step       wait for SPACE before each move
    \\  -speed N            moves per second, 1 to 60 (default 8)
    \\  -size N             board size, 5 to 40 (default 10)
    \\  -update RULE        q-learning or expected-sarsa
    \\  -seed N             make a run reproducible
    \\  -lobby              open the lobby with the other options applied
    \\  -help               show this message
    \\
;

pub const ParseError = error{InvalidArguments} || std.Io.Writer.Error;

session_count: u32,
maybe_load_path: ?[]const u8,
maybe_save_path: ?[]const u8,
is_visual: bool,
is_learning: bool,
is_step_by_step: bool,
steps_per_second: u8,
board_size: u8,
maybe_update_rule: ?Agent.UpdateRule,
maybe_seed: ?u64,
is_lobby: bool,
is_help: bool,

pub const default: Self = .{
    .session_count = 1,
    .maybe_load_path = null,
    .maybe_save_path = null,
    .is_visual = true,
    .is_learning = true,
    .is_step_by_step = false,
    .steps_per_second = 8,
    .board_size = Board.default_size,
    .maybe_update_rule = null,
    .maybe_seed = null,
    .is_lobby = false,
    .is_help = false,
};

const Option = enum {
    @"-sessions",
    @"-load",
    @"-save",
    @"-visual",
    @"-dontlearn",
    @"-step-by-step",
    @"-speed",
    @"-size",
    @"-update",
    @"-seed",
    @"-lobby",
    @"-help",
};

const Switch = enum { on, off };

const Arguments = struct {
    values: []const []const u8,
    index: usize,
    errors: *std.Io.Writer,

    fn next(self: *Arguments) ?[]const u8 {
        if (self.index == self.values.len) {
            return null;
        }

        defer self.index += 1;
        return self.values[self.index];
    }

    fn text(self: *Arguments, option: Option) ParseError![]const u8 {
        return self.next() orelse self.fail("{t} needs a value", .{option});
    }

    fn integer(self: *Arguments, comptime Integer: type, option: Option, minimum: Integer, maximum: Integer) ParseError!Integer {
        const value = try self.text(option);

        if (std.fmt.parseInt(Integer, value, 10)) |number| {
            if (number >= minimum and number <= maximum) {
                return number;
            }
        } else |_| {}

        return self.fail("{t} needs a number from {d} to {d}, got '{s}'", .{ option, minimum, maximum, value });
    }

    fn choice(self: *Arguments, comptime Choice: type, option: Option) ParseError!Choice {
        const value = try self.text(option);
        return std.meta.stringToEnum(Choice, value) orelse self.fail("{t} does not accept '{s}'", .{ option, value });
    }

    fn fail(self: *Arguments, comptime format: []const u8, values: anytype) ParseError {
        try self.errors.print("snake: " ++ format ++ "\n", values);
        return error.InvalidArguments;
    }
};

pub fn parse(values: []const []const u8, errors: *std.Io.Writer) ParseError!Self {
    var arguments: Arguments = .{ .values = values, .index = 0, .errors = errors };
    var self = default;
    self.is_lobby = values.len == 0;

    while (arguments.next()) |name| {
        const option = std.meta.stringToEnum(Option, name) orelse {
            return arguments.fail("unknown option '{s}', try -help", .{name});
        };

        switch (option) {
            .@"-sessions" => self.session_count = try arguments.integer(u32, option, 1, std.math.maxInt(u32)),
            .@"-load" => self.maybe_load_path = try arguments.text(option),
            .@"-save" => self.maybe_save_path = try arguments.text(option),
            .@"-visual" => self.is_visual = try arguments.choice(Switch, option) == .on,
            .@"-dontlearn" => self.is_learning = false,
            .@"-step-by-step" => self.is_step_by_step = true,
            .@"-speed" => self.steps_per_second = try arguments.integer(u8, option, 1, Playback.max_steps_per_second),
            .@"-size" => self.board_size = try arguments.integer(u8, option, Board.min_size, Board.max_size),
            .@"-update" => self.maybe_update_rule = try arguments.choice(Agent.UpdateRule, option),
            .@"-seed" => self.maybe_seed = try arguments.integer(u64, option, 0, std.math.maxInt(u64)),
            .@"-lobby" => self.is_lobby = true,
            .@"-help" => self.is_help = true,
        }
    }

    if (!self.is_visual and (self.is_step_by_step or self.is_lobby)) {
        return arguments.fail("-step-by-step and -lobby need -visual on", .{});
    }

    if (!self.is_learning and self.maybe_update_rule != null) {
        return arguments.fail("-update has no effect with -dontlearn", .{});
    }

    return self;
}
