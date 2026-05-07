// High-level HTTP filter context types.

const std = @import("std");
const abi = @import("abi.zig");
const registry = @import("registry.zig");

pub const HeadersAction = enum(i32) {
    Continue      = 0,
    StopIteration = 1,
    StopAndBuffer = 3,
    StopAndWatermark = 4,
};

pub const BodyAction = enum(i32) {
    Continue         = 0,
    StopAndBuffer    = 1,
    StopAndWatermark = 2,
    StopNoBuffer     = 3,
};

pub const TrailersAction = enum(i32) {
    Continue      = 0,
    StopIteration = 1,
};

pub const RequestContext = struct {
    envoy_ptr:     abi.FilterEnvoyPtr,
    filter_handle: ?*registry.FilterHandle = null,

    pub fn requestHeader(self: *const RequestContext, key: []const u8) ?[]const u8 {
        return abi.getRequestHeader(self.envoy_ptr, key);
    }

    pub fn setRequestHeader(self: *const RequestContext, key: []const u8, value: []const u8) void {
        abi.setRequestHeader(self.envoy_ptr, key, value);
    }

    pub fn removeRequestHeader(self: *const RequestContext, key: []const u8) void {
        abi.removeRequestHeader(self.envoy_ptr, key);
    }

    /// sendLocalReply queues a local reply to be sent via the Envoy scheduler.
    /// After calling this, return HeadersAction.StopIteration from your callback.
    /// The SDK sends the response in on_http_filter_scheduled (safe event loop context).
    pub fn sendLocalReply(
        self: *const RequestContext,
        status: u32,
        body: []const u8,
        headers: []const abi.HeaderEntry,
    ) void {
        _ = headers;
        const fh = self.filter_handle orelse return;
        fh.reply.active = true;
        fh.reply.status = status;
        const n = @min(body.len, registry.MAX_REPLY_BODY);
        @memcpy(fh.reply.body[0..n], body[0..n]);
        fh.reply.body_len = n;
        // Spawn thread to call scheduler_commit from outside the callback stack.
        // The scheduler posts to the event loop; on_http_filter_scheduled fires
        // AFTER the current dispatch cycle completes (dispatching_=0).
        // TEST: no scheduler_commit at all - does this crash?
        // If not, the crash is caused by scheduler_commit timing.
    }

    pub fn continueDecoding(self: *const RequestContext) void {
        abi.continueDecoding(self.envoy_ptr);
    }
};

pub const ResponseContext = struct {
    envoy_ptr: abi.FilterEnvoyPtr,

    pub fn responseHeader(self: *const ResponseContext, key: []const u8) ?[]const u8 {
        return abi.getResponseHeader(self.envoy_ptr, key);
    }

    pub fn setResponseHeader(self: *const ResponseContext, key: []const u8, value: []const u8) void {
        abi.setResponseHeader(self.envoy_ptr, key, value);
    }

    pub fn removeResponseHeader(self: *const ResponseContext, key: []const u8) void {
        abi.removeResponseHeader(self.envoy_ptr, key);
    }

    pub fn continueEncoding(self: *const ResponseContext) void {
        abi.continueEncoding(self.envoy_ptr);
    }
};
