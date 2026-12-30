pub const Action = enum(u2) {
    up,
    left,
    down,
    right,
};

pub const Sight = enum(u2) {
    danger,
    red_apple,
    green_apple,
    clear,
};

pub const State = packed struct(u8) {
    up: Sight,
    left: Sight,
    down: Sight,
    right: Sight,
};

pub const Reward = f32;
