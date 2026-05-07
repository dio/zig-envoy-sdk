
const std = @import("std");
const envoy = @import("envoy");

comptime { envoy.makeAbiHooks(.{HelloConfig}); }

const HelloConfig = struct {
    pub const filter_name = "hello";
    pub fn init(raw: []const u8, allocator: std.mem.Allocator) !HelloConfig {
        _ = raw; _ = allocator; return .{};
    }
    pub fn deinit(self: *HelloConfig, allocator: std.mem.Allocator) void { _ = self; _ = allocator; }
    pub fn newFilter(self: *const HelloConfig, allocator: std.mem.Allocator) !HelloFilter {
        _ = self; _ = allocator; return .{};
    }
};

const HelloFilter = struct {
    pub fn onRequestHeaders(self: *HelloFilter, ctx: *envoy.RequestContext) envoy.HeadersAction {
        _ = self;
        ctx.setRequestHeader("x-hello", "from-zig");
        envoy.log.info("hello: request processed", .{});
        return .Continue;
    }
};
