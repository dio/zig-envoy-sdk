const std = @import("std");

pub const StopFlag = std.atomic.Value(bool);

pub const Group = struct {
    allocator: std.mem.Allocator,
    threads: std.ArrayListUnmanaged(std.Thread),
    flag: StopFlag,

    pub fn init(allocator: std.mem.Allocator) Group {
        return .{
            .allocator = allocator,
            .threads = .empty,
            .flag = StopFlag.init(false),
        };
    }

    /// addThread spawns a background thread that receives *StopFlag as first arg.
    ///
    ///   try g.addThread(refreshLoop, .{ cache, interval });
    ///
    ///   fn refreshLoop(flag: *StopFlag, cache: *Cache, interval: u64) void {
    ///       while (!flag.load(.acquire)) {
    ///           cache.refresh();
    ///           std.time.sleep(interval);
    ///       }
    ///   }
    pub fn addThread(
        self: *Group,
        comptime func: anytype,
        args: anytype,
    ) !void {
        const ArgsType = @TypeOf(args);
        const thread = try std.Thread.spawn(
            .{},
            struct {
                fn run(f: *StopFlag, a: ArgsType) void {
                    @call(.auto, func, .{f} ++ a);
                }
            }.run,
            .{ &self.flag, args },
        );
        try self.threads.append(self.allocator, thread);
    }

    /// shutdown signals all threads to exit and waits for them.
    pub fn shutdown(self: *Group) void {
        self.flag.store(true, .release);
        for (self.threads.items) |t| t.join();
        self.threads.clearRetainingCapacity();
    }

    pub fn deinit(self: *Group) void {
        self.shutdown();
        self.threads.deinit(self.allocator);
    }

    /// isStopped returns true if shutdown has been requested.
    pub fn isStopped(self: *const Group) bool {
        return self.flag.load(.acquire);
    }
};
