const std = @import("std");
const support = @import("support.zig");
const interpreter = @import("../interpreter.zig");
const Agent = @import("../Agent.zig");
const State = @import("../messages.zig").State;

test "IV.4: every event has the reward sign and order suggested by the subject" {
    const green_apple = interpreter.rewardFor(.ate_green_apple);
    const red_apple = interpreter.rewardFor(.ate_red_apple);
    const nothing = interpreter.rewardFor(.moved);
    const wall = interpreter.rewardFor(.hit_wall);

    try std.testing.expect(green_apple > 0);
    try std.testing.expect(nothing < 0);
    try std.testing.expect(red_apple < nothing);
    try std.testing.expect(wall < red_apple);
    try std.testing.expectEqual(wall, interpreter.rewardFor(.hit_itself));
    try std.testing.expectEqual(wall, interpreter.rewardFor(.length_dropped_to_zero));
}

test "IV.4: a reward changes the chance of repeating the action in the same state" {
    var generator: std.Random.DefaultPrng = .init(1);
    const state: State = .{ .up = .clear, .left = .clear, .down = .clear, .right = .clear };
    var agent: Agent = .untrained;
    agent.session_count = std.math.maxInt(u32);

    agent.learn(state, .left, interpreter.green_apple_reward, null);

    for (0..100) |_| {
        try std.testing.expectEqual(.left, agent.chooseAction(state, generator.random()));
    }

    agent.learn(state, .left, interpreter.game_over_reward, null);

    for (0..100) |_| {
        try std.testing.expect(agent.chooseAction(state, generator.random()) != .left);
    }
}

test "IV.4: the trained snake reaches the goal of 10 cells and survives" {
    var statistics = try support.evaluateModel("models/10000sess.txt", 1000, 10);
    defer statistics.deinit(support.gpa);

    try std.testing.expect(statistics.countReaching(10) >= 950);
    try std.testing.expect(statistics.max_duration >= 300);
}
