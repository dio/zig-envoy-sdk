// Logging helpers.

const c = @cImport({ @cInclude("abi.h"); });
const std = @import("std");

// Re-export so callers just use log.LogLevel
pub const LogLevel = enum { trace, debug, info, warn, err, critical };

// C enums in Zig 0.16 are c_int, not Zig enum types. Use the constants directly.
fn toAbi(level: LogLevel) c_int {
    return switch (level) {
        .trace    => c.envoy_dynamic_module_type_log_level_Trace,
        .debug    => c.envoy_dynamic_module_type_log_level_Debug,
        .info     => c.envoy_dynamic_module_type_log_level_Info,
        .warn     => c.envoy_dynamic_module_type_log_level_Warn,
        .err      => c.envoy_dynamic_module_type_log_level_Error,
        .critical => c.envoy_dynamic_module_type_log_level_Critical,
    };
}

pub fn log(level: LogLevel, comptime fmt: []const u8, args: anytype) void {
    const abi_level = toAbi(level);
    if (!c.envoy_dynamic_module_callback_log_enabled(@intCast(abi_level))) return;
    var buf: [1024]u8 = undefined;
    const msg = std.fmt.bufPrint(&buf, fmt, args) catch buf[0..];
    c.envoy_dynamic_module_callback_log(@intCast(abi_level), .{ .ptr = msg.ptr, .length = msg.len });
}

pub fn trace(comptime fmt: []const u8, args: anytype) void { log(.trace, fmt, args); }
pub fn debug(comptime fmt: []const u8, args: anytype) void { log(.debug, fmt, args); }
pub fn info(comptime fmt: []const u8, args: anytype) void  { log(.info,  fmt, args); }
pub fn warn(comptime fmt: []const u8, args: anytype) void  { log(.warn,  fmt, args); }
pub fn err(comptime fmt: []const u8, args: anytype) void   { log(.err,   fmt, args); }
