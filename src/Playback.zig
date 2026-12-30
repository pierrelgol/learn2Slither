const Config = @import("Config.zig");

const Self = @This();

pub const max_steps_per_second = 60;

pub const Key = enum {
    up,
    down,
    left,
    right,
    enter,
    space,
    p,
    s,
};

steps_per_second: u8,
is_step_by_step: bool,
is_step_requested: bool,
waited_seconds: f32,

pub fn init(config: *const Config) Self {
    return .{
        .steps_per_second = config.steps_per_second,
        .is_step_by_step = config.is_step_by_step,
        .is_step_requested = false,
        .waited_seconds = 0,
    };
}

pub fn press(self: *Self, key: Key) void {
    switch (key) {
        .up => self.steps_per_second = faster(self.steps_per_second),
        .down => self.steps_per_second = slower(self.steps_per_second),
        .p => self.is_step_by_step = !self.is_step_by_step,
        .space => self.is_step_requested = self.is_step_by_step,
        .left, .right, .enter, .s => {},
    }
}

pub fn shouldStep(self: *Self, frame_seconds: f32) bool {
    defer self.is_step_requested = false;

    if (self.is_step_by_step) {
        return self.is_step_requested;
    }

    const step_seconds = 1 / @as(f32, @floatFromInt(self.steps_per_second));
    self.waited_seconds += frame_seconds;

    if (self.waited_seconds < step_seconds) {
        return false;
    }

    self.waited_seconds = @min(self.waited_seconds - step_seconds, step_seconds);
    return true;
}

pub fn faster(steps_per_second: u8) u8 {
    return @min(steps_per_second *| 2, max_steps_per_second);
}

pub fn slower(steps_per_second: u8) u8 {
    return @max(steps_per_second / 2, 1);
}
