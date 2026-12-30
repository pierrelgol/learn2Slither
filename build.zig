const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const raylib = b.addTranslateC(.{
        .root_source_file = b.path("src/c.h"),
        .target = target,
        .optimize = optimize,
    });
    raylib.linkSystemLibrary("raylib", .{});
    const raylib_module = raylib.createModule();

    const snake = b.addExecutable(.{
        .name = "snake",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "raylib", .module = raylib_module }},
        }),
    });
    b.installArtifact(snake);

    const run_snake = b.addRunArtifact(snake);
    run_snake.addPassthruArgs();
    b.step("run", "Run the snake").dependOn(&run_snake.step);

    const test_options = b.addOptions();
    test_options.addOptionPath("snake_path", snake.getEmittedBin());
    const test_options_module = test_options.createModule();

    const test_filters = b.option([]const []const u8, "filter", "Run only the tests whose name contains this text") orelse &.{};

    const test_suites = [_]struct { step: []const u8, description: []const u8, root: []const u8 }{
        .{ .step = "test", .description = "Run every test that needs no window", .root = "src/tests.zig" },
        .{ .step = "test-window", .description = "Run the display tests in a hidden window", .root = "src/window_tests.zig" },
    };

    for (test_suites) |suite| {
        const tests = b.addTest(.{
            .name = suite.step,
            .filters = test_filters,
            .root_module = b.createModule(.{
                .root_source_file = b.path(suite.root),
                .target = target,
                .optimize = optimize,
                .imports = &.{
                    .{ .name = "raylib", .module = raylib_module },
                    .{ .name = "options", .module = test_options_module },
                },
            }),
        });

        const run_tests = b.addRunArtifact(tests);
        run_tests.setCwd(b.path("."));
        run_tests.has_side_effects = true;
        b.step(suite.step, suite.description).dependOn(&run_tests.step);
    }
}
