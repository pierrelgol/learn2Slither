const std = @import("std");
const display = @import("display.zig");
const Agent = @import("Agent.zig");
const Board = @import("Board.zig");
const Config = @import("Config.zig");
const Lobby = @import("Lobby.zig");
const Playback = @import("Playback.zig");
const Session = @import("Session.zig");
const Statistics = @import("Statistics.zig");

const Self = @This();

const models_directory = "models";
const snapshot_path = models_directory ++ "/snapshot.txt";

io: std.Io,
gpa: std.mem.Allocator,
arena: std.mem.Allocator,
random: std.Random,
output: *std.Io.Writer,

pub fn run(self: *const Self, config: Config) !void {
    if (!config.is_visual) {
        return self.play(config);
    }

    try display.open();
    defer display.close();

    if (config.is_lobby) {
        return self.runLobby(config);
    }

    try self.play(config);
}

fn runLobby(self: *const Self, config: Config) !void {
    var lobby: Lobby = .init(config, try self.findModels());

    while (!display.isCloseRequested()) {
        display.drawLobby(&lobby);
        const key = display.pressedKey() orelse continue;

        if (!lobby.press(key)) {
            continue;
        }

        lobby.message = "";
        self.play(lobby.config) catch |play_error| {
            lobby.message = explain(play_error);
        };
        lobby.model_paths = try self.findModels();
    }
}

fn play(self: *const Self, config: Config) !void {
    var agent = try self.prepareAgent(config);
    var playback: Playback = .init(&config);
    var statistics: Statistics = .empty;
    defer statistics.deinit(self.gpa);

    if (config.maybe_save_path) |save_path| {
        try self.checkWritable(save_path);
    }

    for (0..config.session_count) |_| {
        var session: Session = .init(.init(config.board_size, self.random));

        if (config.is_visual) {
            try self.watchSession(&session, &agent, &playback, &statistics, config);
        } else {
            while (session.maybe_ending == null) {
                session.step(&agent, self.random);
            }
        }

        try statistics.record(self.gpa, &session);

        if (session.maybe_ending == .interrupted) {
            break;
        }

        agent.finishSession();
    }

    try self.output.print("Game over, max length = {d}, max duration = {d}\n", .{
        statistics.max_length,
        statistics.max_duration,
    });
    try self.output.print("Mean length = {d:.1}, sessions reaching length 10 = {d}/{d}\n", .{
        statistics.meanLength(),
        statistics.countReaching(10),
        statistics.lengths.items.len,
    });

    if (config.maybe_save_path) |save_path| {
        try self.saveAgent(&agent, save_path);
    }

    try self.output.flush();

    if (config.is_visual) {
        showResults(&statistics);
    }
}

fn prepareAgent(self: *const Self, config: Config) !Agent {
    var agent: Agent = .untrained;

    if (config.maybe_load_path) |load_path| {
        agent = try .load(self.io, self.gpa, load_path);
        try self.output.print("Load trained model from {s}\n", .{load_path});
    }

    agent.is_learning = config.is_learning;
    agent.update_rule = config.maybe_update_rule orelse agent.update_rule;
    return agent;
}

pub fn watchSession(
    self: *const Self,
    session: *Session,
    agent: *Agent,
    playback: *Playback,
    statistics: *const Statistics,
    config: Config,
) !void {
    try session.vision.write(self.output);
    try self.output.flush();

    while (session.maybe_ending == null) {
        display.drawSession(session, agent, playback, statistics, config.session_count);

        if (display.isCloseRequested()) {
            session.maybe_ending = .interrupted;
            break;
        }

        while (display.pressedKey()) |key| {
            try self.handleKey(key, agent, playback, config);
        }

        if (playback.shouldStep(display.frameSeconds())) {
            session.step(agent, self.random);
            try self.describeStep(session);
        }
    }

    const ending = session.maybe_ending orelse unreachable;
    try self.output.print("Session {d}/{d}: {s}, max length = {d}, duration = {d}\n\n", .{
        statistics.lengths.items.len + 1,
        config.session_count,
        ending.description(),
        session.max_length,
        session.duration,
    });
}

pub fn handleKey(self: *const Self, key: Playback.Key, agent: *const Agent, playback: *Playback, config: Config) !void {
    playback.press(key);

    if (key == .s) {
        self.saveAgent(agent, config.maybe_save_path orelse snapshot_path) catch |save_error| {
            try self.output.print("snake: {s}\n", .{explain(save_error)});
        };
        try self.output.flush();
    }
}

pub fn describeStep(self: *const Self, session: *const Session) !void {
    const action = session.maybe_last_action orelse unreachable;
    var name_buffer: [8]u8 = undefined;
    try self.output.print("\n{s}\n\n", .{std.ascii.upperString(&name_buffer, @tagName(action))});

    if (session.maybe_ending == null) {
        try session.vision.write(self.output);
    }

    try self.output.flush();
}

pub fn explain(app_error: anyerror) []const u8 {
    return switch (app_error) {
        error.InvalidModel, error.StreamTooLong => "this file is not a learn2slither model",
        error.FileNotFound => "file not found",
        error.IsDir => "this path is a directory",
        error.NotDir => "a parent of this path is not a directory",
        error.AccessDenied, error.PermissionDenied => "permission denied",
        error.WindowUnavailable => "cannot open a window, try -visual off",
        else => @errorName(app_error),
    };
}

fn showResults(statistics: *const Statistics) void {
    while (!display.isCloseRequested()) {
        display.drawResults(statistics);

        if (display.pressedKey() == .enter) {
            return;
        }
    }
}

pub fn checkWritable(self: *const Self, path: []const u8) !void {
    if (path.len == 0) {
        return error.FileNotFound;
    }

    const directory = std.Io.Dir.cwd();
    var atomic_file = try directory.createFileAtomic(self.io, path, .{ .make_path = true, .replace = true });
    atomic_file.deinit(self.io);

    const file = directory.openFile(self.io, path, .{ .mode = .write_only }) catch |open_error| switch (open_error) {
        error.FileNotFound => return,
        else => return open_error,
    };
    file.close(self.io);
}

fn saveAgent(self: *const Self, agent: *const Agent, path: []const u8) !void {
    try agent.save(self.io, path);
    try self.output.print("Save learning state in {s}\n", .{path});
}

fn findModels(self: *const Self) ![]const []const u8 {
    var paths: std.ArrayList([]const u8) = .empty;
    var directory = std.Io.Dir.cwd().openDir(self.io, models_directory, .{ .iterate = true }) catch return paths.items;
    defer directory.close(self.io);

    var entries = directory.iterate();

    while (try entries.next(self.io)) |entry| {
        if (std.mem.endsWith(u8, entry.name, ".txt")) {
            try paths.append(self.arena, try self.arena.print(models_directory ++ "/{s}", .{entry.name}));
        }
    }

    std.mem.sort([]const u8, paths.items, {}, isPathBefore);
    return paths.items;
}

fn isPathBefore(_: void, first: []const u8, second: []const u8) bool {
    return std.mem.lessThan(u8, first, second);
}
