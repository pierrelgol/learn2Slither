const std = @import("std");
const messages = @import("messages.zig");
const Action = messages.Action;
const Reward = messages.Reward;
const State = messages.State;

const Self = @This();

pub const learning_rate: f32 = 0.1;
pub const discount: f32 = 0.95;
pub const exploration_half_life: f32 = 5;

const state_count = 1 << @bitSizeOf(State);
const action_count = std.enums.values(Action).len;
const file_header = "learn2slither";
const file_size_limit = 1 << 20;
const q_value_limit: f32 = 1e6;

pub const UpdateRule = enum {
    @"q-learning",
    @"expected-sarsa",
};

pub const LoadError = error{InvalidModel} || std.Io.Dir.ReadFileAllocError;

q_table: [state_count][action_count]f32,
session_count: u32,
update_rule: UpdateRule,
is_learning: bool,

pub const untrained: Self = .{
    .q_table = @splat(@splat(0)),
    .session_count = 0,
    .update_rule = .@"q-learning",
    .is_learning = true,
};

pub fn qValues(self: *const Self, state: State) *const [action_count]f32 {
    return &self.q_table[@backingInt(state)];
}

pub fn explorationRate(self: *const Self) f32 {
    if (!self.is_learning) {
        return 0;
    }

    return exploration_half_life / (exploration_half_life + @as(f32, @floatFromInt(self.session_count)));
}

pub fn chooseAction(self: *const Self, state: State, random: std.Random) Action {
    if (random.float(f32) < self.explorationRate()) {
        return random.enumValue(Action);
    }

    return self.bestAction(state, random);
}

pub fn learn(self: *Self, state: State, action: Action, reward: Reward, maybe_next_state: ?State) void {
    if (!self.is_learning) {
        return;
    }

    const target = reward + discount * self.futureValue(maybe_next_state);
    const q_value = &self.q_table[@backingInt(state)][@backingInt(action)];
    q_value.* += learning_rate * (target - q_value.*);
}

pub fn finishSession(self: *Self) void {
    if (self.is_learning) {
        self.session_count +|= 1;
    }
}

pub fn write(self: *const Self, writer: *std.Io.Writer) std.Io.Writer.Error!void {
    try writer.print("{s} {t} {d}\n", .{ file_header, self.update_rule, self.session_count });

    for (self.q_table) |q_values| {
        try writer.print("{d} {d} {d} {d}\n", .{ q_values[0], q_values[1], q_values[2], q_values[3] });
    }
}

pub fn parse(text: []const u8) error{InvalidModel}!Self {
    var tokens = std.mem.tokenizeAny(u8, text, " \r\n");
    var self = untrained;

    if (!std.mem.eql(u8, try nextToken(&tokens), file_header)) {
        return error.InvalidModel;
    }

    self.update_rule = std.meta.stringToEnum(UpdateRule, try nextToken(&tokens)) orelse return error.InvalidModel;
    self.session_count = std.fmt.parseInt(u32, try nextToken(&tokens), 10) catch return error.InvalidModel;

    for (&self.q_table) |*q_values| {
        for (q_values) |*q_value| {
            q_value.* = std.fmt.parseFloat(f32, try nextToken(&tokens)) catch return error.InvalidModel;

            if (!(@abs(q_value.*) <= q_value_limit)) {
                return error.InvalidModel;
            }
        }
    }

    if (tokens.next() != null) {
        return error.InvalidModel;
    }

    return self;
}

pub fn save(self: *const Self, io: std.Io, path: []const u8) !void {
    var atomic_file = try std.Io.Dir.cwd().createFileAtomic(io, path, .{ .make_path = true, .replace = true });
    defer atomic_file.deinit(io);

    var buffer: [4096]u8 = undefined;
    var file_writer = atomic_file.file.writer(io, &buffer);
    try self.write(&file_writer.interface);
    try file_writer.interface.flush();
    try atomic_file.replace(io);
}

pub fn load(io: std.Io, gpa: std.mem.Allocator, path: []const u8) LoadError!Self {
    const text = try std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(file_size_limit));
    defer gpa.free(text);

    return parse(text);
}

fn bestAction(self: *const Self, state: State, random: std.Random) Action {
    const q_values = self.qValues(state);
    var best = random.enumValue(Action);

    for (std.enums.values(Action)) |action| {
        if (q_values[@backingInt(action)] > q_values[@backingInt(best)]) {
            best = action;
        }
    }

    return best;
}

fn futureValue(self: *const Self, maybe_next_state: ?State) f32 {
    const next_state = maybe_next_state orelse return 0;
    const q_values: @Vector(action_count, f32) = self.qValues(next_state).*;
    const best_value = @reduce(.Max, q_values);
    const mean_value = @reduce(.Add, q_values) / action_count;

    return switch (self.update_rule) {
        .@"q-learning" => best_value,
        .@"expected-sarsa" => std.math.lerp(best_value, mean_value, self.explorationRate()),
    };
}

fn nextToken(tokens: *std.mem.TokenIterator(u8, .any)) error{InvalidModel}![]const u8 {
    return tokens.next() orelse error.InvalidModel;
}
