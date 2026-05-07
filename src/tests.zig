
const std = @import("std");
const testing = std.testing;

fn sleepMs(ms: u64) void {
    const req = std.posix.timespec{ .sec = 0, .nsec = @intCast(ms * 1_000_000) };
    var rem: std.posix.timespec = undefined;
    _ = std.posix.system.nanosleep(&req, &rem);
}

test "HeadersAction enum values match ABI" {
    const http = @import("http.zig");
    try testing.expectEqual(@as(i32, 0), @intFromEnum(http.HeadersAction.Continue));
    try testing.expectEqual(@as(i32, 1), @intFromEnum(http.HeadersAction.StopIteration));
    try testing.expectEqual(@as(i32, 3), @intFromEnum(http.HeadersAction.StopAndBuffer));
}

test "BodyAction enum values match ABI" {
    const http = @import("http.zig");
    try testing.expectEqual(@as(i32, 0), @intFromEnum(http.BodyAction.Continue));
    try testing.expectEqual(@as(i32, 1), @intFromEnum(http.BodyAction.StopAndBuffer));
    try testing.expectEqual(@as(i32, 3), @intFromEnum(http.BodyAction.StopNoBuffer));
}

test "Group starts and stops threads" {
    const group = @import("group.zig");
    const Group = group.Group;
    const StopFlag = group.StopFlag;

    var ran = std.atomic.Value(bool).init(false);

    const worker = struct {
        fn run(flag: *StopFlag, r: *std.atomic.Value(bool)) void {
            r.store(true, .release);
            while (!flag.load(.acquire)) {
                const req = std.posix.timespec{ .sec = 0, .nsec = 1_000_000 };
                var rem: std.posix.timespec = undefined;
                _ = std.posix.system.nanosleep(&req, &rem);
            }
        }
    }.run;

    var g = Group.init(testing.allocator);
    defer g.deinit();

    try g.addThread(worker, .{&ran});

    // Wait up to 100ms for thread to set ran=true.
    var i: usize = 0;
    while (!ran.load(.acquire) and i < 100) : (i += 1) {
        sleepMs(1);
    }

    try testing.expect(ran.load(.acquire));
    g.shutdown();
}
