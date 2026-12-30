const std = @import("std");
const support = @import("support.zig");
const Agent = @import("../Agent.zig");
const App = @import("../App.zig");
const Config = @import("../Config.zig");
const Playback = @import("../Playback.zig");
const Session = @import("../Session.zig");
const messages = @import("../messages.zig");
const Action = messages.Action;
const State = messages.State;

const state: State = .{ .up = .clear, .left = .danger, .down = .clear, .right = .green_apple };
const next_state: State = .{ .up = .danger, .left = .clear, .down = .clear, .right = .clear };

fn indexOf(any_state: State) usize {
    return @backingInt(any_state);
}

fn agentWithKnownFuture(update_rule: Agent.UpdateRule) Agent {
    var agent: Agent = .untrained;
    agent.update_rule = update_rule;
    agent.q_table[indexOf(state)][3] = 2;
    agent.q_table[indexOf(next_state)] = .{ -8, 4, 0, 0 };
    return agent;
}

test "IV.5: the Q-table holds one value per state and action" {
    const agent: Agent = .untrained;

    try std.testing.expectEqual(256, agent.q_table.len);
    try std.testing.expectEqual(4, agent.qValues(state).len);
}

test "IV.5: Q-learning moves the value toward reward plus discounted best future value" {
    var agent = agentWithKnownFuture(.@"q-learning");
    agent.learn(state, .right, 10, next_state);

    try std.testing.expectApproxEqAbs(2 + 0.1 * (10 + 0.95 * 4 - 2), agent.qValues(state)[3], 1e-5);
}

test "IV.5: a game over has no future value" {
    var agent = agentWithKnownFuture(.@"q-learning");
    agent.learn(state, .right, -100, null);

    try std.testing.expectApproxEqAbs(2 + 0.1 * (-100 - 2), agent.qValues(state)[3], 1e-5);
}

test "IV.5: expected SARSA is the alternate rule and averages over exploration" {
    var agent = agentWithKnownFuture(.@"expected-sarsa");
    agent.session_count = 15;
    agent.learn(state, .right, 10, next_state);

    const expected_future = 0.75 * 4 + 0.25 * -1;
    try std.testing.expectApproxEqAbs(2 + 0.1 * (10 + 0.95 * expected_future - 2), agent.qValues(state)[3], 1e-5);
}

test "IV.5: a session teaches with the state after the move and nothing after a game over" {
    var generator: std.Random.DefaultPrng = .init(1);
    var agent = support.agentGoingUp();
    var session: Session = .init(support.boardWithSnake(&.{ support.at(1, 5), support.at(2, 5) }));
    const first_state = session.vision.state();
    const wall_state: State = .{ .up = .danger, .left = .clear, .down = .danger, .right = .clear };
    agent.q_table[indexOf(wall_state)][0] = 7;

    session.step(&agent, generator.random());
    try std.testing.expectEqual(wall_state, session.vision.state());
    try std.testing.expectApproxEqAbs(1 + 0.1 * (-1 + 0.95 * 7 - 1), agent.qValues(first_state)[0], 1e-4);

    session.step(&agent, generator.random());
    try std.testing.expectApproxEqAbs(7 + 0.1 * (-100 - 7), agent.qValues(wall_state)[0], 1e-4);
}

test "IV.5: an update touches one cell of the Q-table" {
    var agent = agentWithKnownFuture(.@"q-learning");
    var expected = agent.q_table;
    agent.learn(state, .right, 10, next_state);
    expected[indexOf(state)][3] = agent.qValues(state)[3];

    try std.testing.expectEqual(expected, agent.q_table);
}

test "IV.5: exploration starts fully random and decays with the sessions" {
    var generator: std.Random.DefaultPrng = .init(1);
    var agent: Agent = .untrained;
    agent.q_table[indexOf(state)] = .{ 0, 0, 0, 1 };
    var counts: std.EnumArray(Action, usize) = .initFill(0);

    for (0..4000) |_| {
        counts.getPtr(agent.chooseAction(state, generator.random())).* += 1;
    }

    for (counts.values) |count| {
        try std.testing.expect(count > 800);
    }

    try std.testing.expectEqual(1, agent.explorationRate());
    agent.session_count = 5;
    try std.testing.expectEqual(0.5, agent.explorationRate());
    agent.session_count = 495;
    try std.testing.expectApproxEqAbs(0.01, agent.explorationRate(), 1e-6);
}

test "IV.5: sessions follow each other and improve the same Q-table" {
    var generator: std.Random.DefaultPrng = .init(1);
    var agent: Agent = .untrained;
    var first_sessions = try support.play(&agent, 100, 10, generator.random());
    defer first_sessions.deinit(support.gpa);
    var later_sessions = try support.play(&agent, 2000, 10, generator.random());
    defer later_sessions.deinit(support.gpa);

    try std.testing.expectEqual(2100, agent.session_count);
    try std.testing.expect(later_sessions.meanLength() > 3 * first_sessions.meanLength());
}

test "IV.5: an exported model restores the exact learning state" {
    var generator: std.Random.DefaultPrng = .init(1);
    var agent: Agent = .untrained;
    agent.update_rule = .@"expected-sarsa";
    var statistics = try support.play(&agent, 200, 10, generator.random());
    defer statistics.deinit(support.gpa);

    var directory = std.testing.tmpDir(.{});
    defer directory.cleanup();
    var path_buffer: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const directory_length = try directory.dir.realPath(support.io, &path_buffer);
    const path = try support.gpa.print("{s}/new/model.txt", .{path_buffer[0..directory_length]});
    defer support.gpa.free(path);

    try agent.save(support.io, path);
    try std.testing.expectEqual(agent, try Agent.load(support.io, support.gpa, path));
}

test "IV.5: the S key exports the model at any time and a failed export keeps the game running" {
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
    const agent = support.agentGoingUp();
    const path = ".zig-cache/any-time.txt";
    defer std.Io.Dir.cwd().deleteFile(support.io, path) catch {};
    var config: Config = .default;
    var playback: Playback = .init(&config);

    config.maybe_save_path = path;
    try app.handleKey(.s, &agent, &playback, config);
    try std.testing.expectEqual(agent, try Agent.load(support.io, support.gpa, path));

    config.maybe_save_path = "models";
    try app.handleKey(.s, &agent, &playback, config);
    try std.testing.expect(std.mem.endsWith(u8, output.written(), "snake: this path is a directory\n"));

    var buffer: [256]u8 = undefined;
    var buffered_output: std.Io.Writer.Discarding = .init(&buffer);
    var buffered_app = app;
    buffered_app.output = &buffered_output.writer;
    try buffered_app.handleKey(.s, &agent, &playback, config);
    try std.testing.expect(buffered_output.fullCount() > 0);
    try std.testing.expectEqual(0, buffered_output.writer.end);
}

test "IV.5: damaged model files are rejected" {
    var output: std.Io.Writer.Allocating = .init(support.gpa);
    defer output.deinit();
    const agent: Agent = .untrained;
    try agent.write(&output.writer);
    const text = output.written();

    _ = try Agent.parse(text);
    try std.testing.expectError(error.InvalidModel, Agent.parse(""));
    try std.testing.expectError(error.InvalidModel, Agent.parse(text[1..]));
    try std.testing.expectError(error.InvalidModel, Agent.parse(text[0 .. text.len - 2]));
    try std.testing.expectError(error.InvalidModel, Agent.parse("learn2slither unknown-rule 1"));

    for ([_][]const u8{ "nan", "inf", "3e38", "0 0" }) |bad_value| {
        const damaged_text = try support.gpa.print("{s}{s}\n", .{ text[0 .. text.len - 2], bad_value });
        defer support.gpa.free(damaged_text);
        try std.testing.expectError(error.InvalidModel, Agent.parse(damaged_text));
    }
}

test "IV.5: without learning the agent never explores and never changes" {
    var generator: std.Random.DefaultPrng = .init(1);
    var agent: Agent = try .load(support.io, support.gpa, "models/100sess.txt");
    agent.is_learning = false;
    const agent_before = agent;
    var statistics = try support.play(&agent, 100, 10, generator.random());
    defer statistics.deinit(support.gpa);

    try std.testing.expectEqual(0, agent.explorationRate());
    try std.testing.expectEqual(agent_before, agent);
}

test "IV.5: without a display the terminal only shows the summary" {
    const result = try support.runSnake(&.{ "-visual", "off", "-sessions", "50" });
    defer support.free(result);

    try std.testing.expect(std.mem.startsWith(u8, result.stdout, "Game over, max length = "));
    try std.testing.expectEqual(2, std.mem.countScalar(u8, result.stdout, '\n'));
}
