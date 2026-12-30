const std = @import("std");
const Agent = @import("Agent.zig");
const Board = @import("Board.zig");
const interpreter = @import("interpreter.zig");
const Action = @import("messages.zig").Action;

const Self = @This();

pub const Ending = enum {
    hit_wall,
    hit_itself,
    length_dropped_to_zero,
    stalled,
    interrupted,

    pub fn description(self: Ending) []const u8 {
        return switch (self) {
            .hit_wall => "hit a wall",
            .hit_itself => "hit itself",
            .length_dropped_to_zero => "length dropped to 0",
            .stalled => "stalled without eating",
            .interrupted => "interrupted",
        };
    }
};

board: Board,
vision: interpreter.Vision,
max_length: usize,
duration: usize,
hunger: usize,
maybe_last_action: ?Action,
maybe_ending: ?Ending,

pub fn init(board: Board) Self {
    return .{
        .board = board,
        .vision = interpreter.look(&board),
        .max_length = board.length,
        .duration = 0,
        .hunger = 0,
        .maybe_last_action = null,
        .maybe_ending = null,
    };
}

pub fn hungerLimit(self: *const Self) usize {
    return 5 * @as(usize, self.board.size) * self.board.size;
}

pub fn step(self: *Self, agent: *Agent, random: std.Random) void {
    std.debug.assert(self.maybe_ending == null);

    const state = self.vision.state();
    const action = agent.chooseAction(state, random);
    const event = self.board.move(action, random);
    const reward = interpreter.rewardFor(event);

    self.maybe_last_action = action;
    self.duration += 1;
    self.hunger += 1;
    self.max_length = @max(self.max_length, self.board.length);

    switch (event) {
        .moved, .ate_red_apple => {},
        .ate_green_apple => self.hunger = 0,
        .hit_wall => self.maybe_ending = .hit_wall,
        .hit_itself => self.maybe_ending = .hit_itself,
        .length_dropped_to_zero => self.maybe_ending = .length_dropped_to_zero,
    }

    if (self.maybe_ending != null) {
        agent.learn(state, action, reward, null);
        return;
    }

    self.vision = interpreter.look(&self.board);
    agent.learn(state, action, reward, self.vision.state());

    if (self.hunger >= self.hungerLimit()) {
        self.maybe_ending = .stalled;
    }
}
