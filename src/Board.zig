const std = @import("std");
const Action = @import("messages.zig").Action;

const Self = @This();

pub const min_size = 5;
pub const default_size = 10;
pub const max_size = 40;
pub const starting_length = 3;
pub const green_apple_count = 2;
pub const red_apple_count = 1;

const max_cell_count = max_size * max_size;

pub const Cell = enum(u8) {
    wall = 'W',
    head = 'H',
    body = 'S',
    green_apple = 'G',
    red_apple = 'R',
    empty = '0',
};

pub const Event = enum {
    moved,
    ate_green_apple,
    ate_red_apple,
    hit_wall,
    hit_itself,
    length_dropped_to_zero,
};

pub const Position = struct {
    row: i8,
    column: i8,

    pub fn neighbor(self: Position, action: Action) Position {
        return switch (action) {
            .up => .{ .row = self.row - 1, .column = self.column },
            .left => .{ .row = self.row, .column = self.column - 1 },
            .down => .{ .row = self.row + 1, .column = self.column },
            .right => .{ .row = self.row, .column = self.column + 1 },
        };
    }
};

size: u8,
length: usize,
cells: [max_cell_count]Cell,
segments: [max_cell_count]Position,

pub fn empty(size: u8) Self {
    std.debug.assert(size >= min_size and size <= max_size);

    return .{
        .size = size,
        .length = 0,
        .cells = @splat(.empty),
        .segments = undefined,
    };
}

pub fn init(size: u8, random: std.Random) Self {
    var self = empty(size);

    var segment = self.randomEmptyPosition(random) orelse unreachable;
    self.appendSegment(segment);

    while (self.length < starting_length) {
        const candidate = segment.neighbor(random.enumValue(Action));

        if (self.at(candidate) == .empty) {
            self.appendSegment(candidate);
            segment = candidate;
        }
    }

    for (0..green_apple_count) |_| {
        self.placeApple(.green_apple, random);
    }

    for (0..red_apple_count) |_| {
        self.placeApple(.red_apple, random);
    }

    return self;
}

pub fn snake(self: *const Self) []const Position {
    return self.segments[0..self.length];
}

pub fn at(self: *const Self, position: Position) Cell {
    if (!self.contains(position)) {
        return .wall;
    }

    return self.cells[self.indexOf(position)];
}

pub fn set(self: *Self, position: Position, cell: Cell) void {
    self.cells[self.indexOf(position)] = cell;
}

pub fn appendSegment(self: *Self, position: Position) void {
    std.debug.assert(self.at(position) == .empty);

    self.segments[self.length] = position;
    self.length += 1;
    self.set(position, .body);
    self.set(self.segments[0], .head);
}

pub fn move(self: *Self, action: Action, random: std.Random) Event {
    std.debug.assert(self.length > 0);

    const destination = self.segments[0].neighbor(action);

    switch (self.at(destination)) {
        .wall => return .hit_wall,
        .head, .body => return .hit_itself,
        .empty => {
            self.pushHead(destination);
            self.popTail();
            return .moved;
        },
        .green_apple => {
            self.pushHead(destination);
            self.placeApple(.green_apple, random);
            return .ate_green_apple;
        },
        .red_apple => {
            self.pushHead(destination);
            self.popTail();
            self.popTail();
            self.placeApple(.red_apple, random);

            if (self.length == 0) {
                return .length_dropped_to_zero;
            }

            return .ate_red_apple;
        },
    }
}

fn contains(self: *const Self, position: Position) bool {
    return position.row >= 0 and position.row < self.size and
        position.column >= 0 and position.column < self.size;
}

fn indexOf(self: *const Self, position: Position) usize {
    std.debug.assert(self.contains(position));

    const row: usize = @intCast(position.row);
    const column: usize = @intCast(position.column);
    return row * self.size + column;
}

fn pushHead(self: *Self, position: Position) void {
    self.set(self.segments[0], .body);
    @memmove(self.segments[1 .. self.length + 1], self.segments[0..self.length]);
    self.segments[0] = position;
    self.length += 1;
    self.set(position, .head);
}

fn popTail(self: *Self) void {
    self.length -= 1;
    self.set(self.segments[self.length], .empty);
}

fn placeApple(self: *Self, apple: Cell, random: std.Random) void {
    const position = self.randomEmptyPosition(random) orelse return;
    self.set(position, apple);
}

fn randomEmptyPosition(self: *const Self, random: std.Random) ?Position {
    const cell_count = @as(usize, self.size) * self.size;
    const empty_count = std.mem.countScalar(Cell, self.cells[0..cell_count], .empty);

    if (empty_count == 0) {
        return null;
    }

    var remaining = random.uintLessThan(usize, empty_count);

    for (self.cells[0..cell_count], 0..) |cell, index| {
        if (cell != .empty) {
            continue;
        }

        if (remaining == 0) {
            return .{
                .row = @intCast(index / self.size),
                .column = @intCast(index % self.size),
            };
        }

        remaining -= 1;
    }

    unreachable;
}
