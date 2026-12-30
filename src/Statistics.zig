const std = @import("std");
const Session = @import("Session.zig");

const Self = @This();

lengths: std.ArrayList(usize),
max_length: usize,
max_duration: usize,
total_length: usize,

pub const empty: Self = .{
    .lengths = .empty,
    .max_length = 0,
    .max_duration = 0,
    .total_length = 0,
};

pub fn deinit(self: *Self, gpa: std.mem.Allocator) void {
    self.lengths.deinit(gpa);
}

pub fn record(self: *Self, gpa: std.mem.Allocator, session: *const Session) std.mem.Allocator.Error!void {
    try self.lengths.append(gpa, session.max_length);
    self.max_length = @max(self.max_length, session.max_length);
    self.max_duration = @max(self.max_duration, session.duration);
    self.total_length += session.max_length;
}

pub fn meanLength(self: *const Self) f64 {
    if (self.lengths.items.len == 0) {
        return 0;
    }

    return @as(f64, @floatFromInt(self.total_length)) / @as(f64, @floatFromInt(self.lengths.items.len));
}

pub fn countReaching(self: *const Self, minimum_length: usize) usize {
    var count: usize = 0;

    for (self.lengths.items) |length| {
        if (length >= minimum_length) {
            count += 1;
        }
    }

    return count;
}
