const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // ---- SDK module ----
    const sdk_mod = b.createModule(.{
        .root_source_file = b.path("src/envoy.zig"),
        .target = target,
        .optimize = optimize,
    });
    sdk_mod.addIncludePath(b.path("src/abi"));

    // ---- Examples ----
    buildExample(b, target, optimize, sdk_mod, "hello");
    buildExample(b, target, optimize, sdk_mod, "auth");

    // ---- Unit tests ----
    const test_mod = b.createModule(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = optimize,
    });
    test_mod.addIncludePath(b.path("src/abi"));

    const sdk_tests = b.addTest(.{
        .root_module = test_mod,
    });

    const run_tests = b.addRunArtifact(sdk_tests);
    const test_step = b.step("test", "Run SDK unit tests");
    test_step.dependOn(&run_tests.step);

    // ---- e2e step ----
    const e2e_step = b.step("e2e", "Build all examples (validates .so output)");
    e2e_step.dependOn(b.getInstallStep());
}

fn buildExample(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    sdk_mod: *std.Build.Module,
    comptime name: []const u8,
) void {
    const mod = b.createModule(.{
        .root_source_file = b.path("examples/" ++ name ++ "/src/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    mod.addImport("envoy", sdk_mod);

    const lib = b.addLibrary(.{
        .name = name,
        .root_module = mod,
        .linkage = .dynamic,
    });

    // On macOS: allow unresolved symbols (Envoy provides callbacks at load time).
    if (target.result.os.tag == .macos) {
        lib.linker_allow_shlib_undefined = true;
    }

    b.installArtifact(lib);
}
