// auth: API key auth from JSON config. Missing key -> 401, wrong key -> 403.
// Config: {"allowed_keys":["key-admin","key-readonly"]}
const std = @import("std");
const envoy = @import("envoy");

comptime { envoy.makeAbiHooks(.{AuthConfig}); }

const AuthConfig = struct {
    pub const filter_name = "auth";

    allocator: std.mem.Allocator,
    allowed: std.StringHashMap(void),

    pub fn init(raw: []const u8, allocator: std.mem.Allocator) !AuthConfig {
        var self = AuthConfig{
            .allocator = allocator,
            .allowed = std.StringHashMap(void).init(allocator),
        };
        if (raw.len == 0) return self;

        const parsed = try std.json.parseFromSlice(
            struct { allowed_keys: []const []const u8 },
            allocator, raw, .{},
        );
        defer parsed.deinit();

        for (parsed.value.allowed_keys) |k| {
            const owned = try allocator.dupe(u8, k);
            try self.allowed.put(owned, {});
        }
        return self;
    }

    pub fn deinit(self: *AuthConfig, allocator: std.mem.Allocator) void {
        var it = self.allowed.keyIterator();
        while (it.next()) |k| allocator.free(k.*);
        self.allowed.deinit();
    }

    pub fn newFilter(self: *const AuthConfig, allocator: std.mem.Allocator) !AuthFilter {
        _ = allocator;
        return .{ .cfg = self };
    }
};

const AuthFilter = struct {
    cfg: *const AuthConfig,

    pub fn onRequestHeaders(self: *AuthFilter, ctx: *envoy.RequestContext) envoy.HeadersAction {
        const key = ctx.requestHeader("x-api-key") orelse {
            ctx.sendLocalReply(401, "missing x-api-key", &.{});
            return .StopIteration;
        };
        if (!self.cfg.allowed.contains(key)) {
            ctx.sendLocalReply(403, "forbidden", &.{});
            return .StopIteration;
        }
        ctx.setRequestHeader("x-user-id", key);
        return .Continue;
    }
};
