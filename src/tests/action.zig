const std = @import("std");
const support = @import("support.zig");
const Agent = @import("../Agent.zig");
const App = @import("../App.zig");
const Session = @import("../Session.zig");
const messages = @import("../messages.zig");
const Action = messages.Action;
const State = messages.State;
const at = support.at;

test "IV.3: the agent has exactly four actions: up, left, down, right" {
    try std.testing.expectEqualSlices(Action, &.{ .up, .left, .down, .right }, std.enums.values(Action));

    const head = at(5, 5);
    try std.testing.expectEqual(at(4, 5), head.neighbor(.up));
    try std.testing.expectEqual(at(5, 4), head.neighbor(.left));
    try std.testing.expectEqual(at(6, 5), head.neighbor(.down));
    try std.testing.expectEqual(at(5, 6), head.neighbor(.right));
}

test "IV.3: the decision depends on the state only" {
    const parameters = @typeInfo(@TypeOf(Agent.chooseAction)).@"fn".param_types;

    try std.testing.expectEqual(3, parameters.len);
    try std.testing.expectEqual(*const Agent, parameters[0]);
    try std.testing.expectEqual(State, parameters[1]);
    try std.testing.expectEqual(std.Random, parameters[2]);
}

test "IV.3: the terminal shows the vision, the action, then the new vision" {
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

    var session: Session = .init(support.subjectBoard());
    session.step(&agent, generator.random());
    try app.describeStep(&session);

    try std.testing.expectEqualStrings(
        \\
        \\UP
        \\
        \\          W
        \\          0
        \\          0
        \\          G
        \\          R
        \\          0
        \\          0
        \\W000000000HW
        \\          S
        \\          S
        \\          0
        \\          W
        \\
    , output.written());
}
