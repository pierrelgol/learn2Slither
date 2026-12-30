const std = @import("std");
const Board = @import("Board.zig");
const messages = @import("messages.zig");
const Action = messages.Action;
const Reward = messages.Reward;
const Sight = messages.Sight;
const State = messages.State;

pub const green_apple_reward: Reward = 10;
pub const red_apple_reward: Reward = -10;
pub const nothing_reward: Reward = -1;
pub const game_over_reward: Reward = -100;

pub const Ray = struct {
    cells: [Board.max_size]Board.Cell,
    length: usize,

    fn cast(board: *const Board, action: Action) Ray {
        var ray: Ray = .{ .cells = undefined, .length = 0 };
        var position = board.snake()[0].neighbor(action);

        while (true) {
            const cell = board.at(position);
            ray.cells[ray.length] = cell;
            ray.length += 1;

            if (cell == .wall) {
                return ray;
            }

            position = position.neighbor(action);
        }
    }

    pub fn visible(self: *const Ray) []const Board.Cell {
        return self.cells[0..self.length];
    }

    fn sight(self: *const Ray) Sight {
        switch (self.cells[0]) {
            .wall, .head, .body => return .danger,
            .red_apple => return .red_apple,
            .green_apple, .empty => {},
        }

        for (self.visible()) |cell| {
            switch (cell) {
                .green_apple => return .green_apple,
                .wall, .head, .body => return .clear,
                .red_apple, .empty => {},
            }
        }

        unreachable;
    }
};

pub const Vision = struct {
    rays: std.EnumArray(Action, Ray),

    pub fn state(self: *const Vision) State {
        return .{
            .up = self.rays.getPtrConst(.up).sight(),
            .left = self.rays.getPtrConst(.left).sight(),
            .down = self.rays.getPtrConst(.down).sight(),
            .right = self.rays.getPtrConst(.right).sight(),
        };
    }

    pub fn write(self: *const Vision, writer: *std.Io.Writer) std.Io.Writer.Error!void {
        const left_length = self.rays.getPtrConst(.left).length;

        var up_cells = std.mem.reverseIterator(self.rays.getPtrConst(.up).visible());
        while (up_cells.next()) |cell| {
            try writeIndented(writer, cell, left_length);
        }

        var left_cells = std.mem.reverseIterator(self.rays.getPtrConst(.left).visible());
        while (left_cells.next()) |cell| {
            try writer.writeByte(@backingInt(cell));
        }

        try writer.writeByte(@backingInt(Board.Cell.head));

        for (self.rays.getPtrConst(.right).visible()) |cell| {
            try writer.writeByte(@backingInt(cell));
        }

        try writer.writeByte('\n');

        for (self.rays.getPtrConst(.down).visible()) |cell| {
            try writeIndented(writer, cell, left_length);
        }
    }

    fn writeIndented(writer: *std.Io.Writer, cell: Board.Cell, indentation: usize) std.Io.Writer.Error!void {
        try writer.splatByteAll(' ', indentation);
        try writer.writeByte(@backingInt(cell));
        try writer.writeByte('\n');
    }
};

pub fn look(board: *const Board) Vision {
    var vision: Vision = .{ .rays = .initUndefined() };

    for (std.enums.values(Action)) |action| {
        vision.rays.set(action, .cast(board, action));
    }

    return vision;
}

pub fn rewardFor(event: Board.Event) Reward {
    return switch (event) {
        .ate_green_apple => green_apple_reward,
        .ate_red_apple => red_apple_reward,
        .moved => nothing_reward,
        .hit_wall, .hit_itself, .length_dropped_to_zero => game_over_reward,
    };
}
