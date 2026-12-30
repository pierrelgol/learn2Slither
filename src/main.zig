const std = @import("std");
const App = @import("App.zig");
const Config = @import("Config.zig");

pub fn main(init: std.process.Init) u8 {
    var output_buffer: [4096]u8 = undefined;
    var output = std.Io.File.stdout().writerStreaming(init.io, &output_buffer);
    var error_buffer: [256]u8 = undefined;
    var errors = std.Io.File.stderr().writerStreaming(init.io, &error_buffer);

    run(init, &output.interface, &errors.interface) catch |run_error| {
        output.interface.flush() catch {};

        if (run_error != error.InvalidArguments) {
            errors.interface.print("snake: {s}\n", .{App.explain(run_error)}) catch {};
        }

        errors.interface.flush() catch {};
        return 1;
    };

    return 0;
}

fn run(init: std.process.Init, output: *std.Io.Writer, errors: *std.Io.Writer) !void {
    const arguments = try init.minimal.args.toSlice(init.arena.allocator());
    const config: Config = try .parse(arguments[@min(1, arguments.len)..], errors);

    if (config.is_help) {
        try output.writeAll(Config.usage);
        try output.flush();
        return;
    }

    var generator: std.Random.DefaultPrng = .init(config.maybe_seed orelse randomSeed(init.io));
    const app: App = .{
        .io = init.io,
        .gpa = init.gpa,
        .arena = init.arena.allocator(),
        .random = generator.random(),
        .output = output,
    };

    try app.run(config);
}

fn randomSeed(io: std.Io) u64 {
    var seed: u64 = undefined;
    io.random(std.mem.asBytes(&seed));
    return seed;
}
