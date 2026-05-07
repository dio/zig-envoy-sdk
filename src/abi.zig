// Raw C ABI bindings for Envoy dynamic modules.
// Direct translation of abi/abi.h into Zig types.
// Filter authors don't use this directly - use the high-level API in envoy.zig.

const std = @import("std");
const c = @cImport({
    @cInclude("abi.h");
});

pub const ABI_VERSION = "v0.0.1";

// --- Opaque pointer types ---

pub const FilterConfigEnvoyPtr = c.envoy_dynamic_module_type_http_filter_config_envoy_ptr;
pub const FilterConfigModulePtr = c.envoy_dynamic_module_type_http_filter_config_module_ptr;
pub const FilterEnvoyPtr = c.envoy_dynamic_module_type_http_filter_envoy_ptr;
pub const FilterModulePtr = c.envoy_dynamic_module_type_http_filter_module_ptr;
pub const SchedulerPtr = c.envoy_dynamic_module_type_http_filter_scheduler_module_ptr;

// --- Buffer types ---

pub const EnvoyBuffer = c.envoy_dynamic_module_type_envoy_buffer;
pub const ModuleBuffer = c.envoy_dynamic_module_type_module_buffer;
pub const EnvoyHttpHeader = c.envoy_dynamic_module_type_envoy_http_header;
pub const ModuleHttpHeader = c.envoy_dynamic_module_type_module_http_header;

// --- Enums ---

pub const HeaderType = c.envoy_dynamic_module_type_http_header_type;
pub const HeaderTypeRequestHeader = c.envoy_dynamic_module_type_http_header_type_RequestHeader;
pub const HeaderTypeRequestTrailer = c.envoy_dynamic_module_type_http_header_type_RequestTrailer;
pub const HeaderTypeResponseHeader = c.envoy_dynamic_module_type_http_header_type_ResponseHeader;
pub const HeaderTypeResponseTrailer = c.envoy_dynamic_module_type_http_header_type_ResponseTrailer;

// C enums are c_int in Zig 0.16 - use the constants directly, not as enum fields.
pub const LogLevel = c_int;
pub const LogLevelTrace = c.envoy_dynamic_module_type_log_level_Trace;
pub const LogLevelDebug = c.envoy_dynamic_module_type_log_level_Debug;
pub const LogLevelInfo = c.envoy_dynamic_module_type_log_level_Info;
pub const LogLevelWarn = c.envoy_dynamic_module_type_log_level_Warn;
pub const LogLevelError = c.envoy_dynamic_module_type_log_level_Error;

// C enums in Zig 0.16 are c_int. Use the constant values directly.
pub const RequestHeadersStatus = c_int;
pub const RequestHeadersStatusContinue = c.envoy_dynamic_module_type_on_http_filter_request_headers_status_Continue;
pub const RequestHeadersStatusStop = c.envoy_dynamic_module_type_on_http_filter_request_headers_status_StopIteration;
pub const RequestHeadersStatusStopAndBuffer = c.envoy_dynamic_module_type_on_http_filter_request_headers_status_StopAllIterationAndBuffer;

pub const RequestBodyStatus = c_int;
pub const RequestBodyStatusContinue = c.envoy_dynamic_module_type_on_http_filter_request_body_status_Continue;
pub const RequestBodyStatusStopAndBuffer = c.envoy_dynamic_module_type_on_http_filter_request_body_status_StopIterationAndBuffer;
pub const RequestBodyStatusStopNoBuffer = c.envoy_dynamic_module_type_on_http_filter_request_body_status_StopIterationNoBuffer;

pub const RequestTrailersStatus = c_int;
pub const RequestTrailersStatusContinue = c.envoy_dynamic_module_type_on_http_filter_request_trailers_status_Continue;
pub const RequestTrailersStatusStop = c.envoy_dynamic_module_type_on_http_filter_request_trailers_status_StopIteration;

pub const ResponseHeadersStatus = c_int;
pub const ResponseHeadersStatusContinue = c.envoy_dynamic_module_type_on_http_filter_response_headers_status_Continue;
pub const ResponseHeadersStatusStop = c.envoy_dynamic_module_type_on_http_filter_response_headers_status_StopIteration;
pub const ResponseHeadersStatusStopAndBuffer = c.envoy_dynamic_module_type_on_http_filter_response_headers_status_StopAllIterationAndBuffer;

pub const ResponseBodyStatus = c_int;
pub const ResponseBodyStatusContinue = c.envoy_dynamic_module_type_on_http_filter_response_body_status_Continue;
pub const ResponseBodyStatusStopAndBuffer = c.envoy_dynamic_module_type_on_http_filter_response_body_status_StopIterationAndBuffer;
pub const ResponseBodyStatusStopNoBuffer = c.envoy_dynamic_module_type_on_http_filter_response_body_status_StopIterationNoBuffer;

pub const ResponseTrailersStatus = c_int;
pub const ResponseTrailersStatusContinue = c.envoy_dynamic_module_type_on_http_filter_response_trailers_status_Continue;
pub const ResponseTrailersStatusStop = c.envoy_dynamic_module_type_on_http_filter_response_trailers_status_StopIteration;

// --- Callback bindings (Envoy provides, module calls) ---

pub fn log_(level: LogLevel, msg: []const u8) void {
    c.envoy_dynamic_module_callback_log(level, .{
        .ptr = msg.ptr,
        .length = msg.len,
    });
}

pub fn logEnabled(level: LogLevel) bool {
    return c.envoy_dynamic_module_callback_log_enabled(level);
}

pub fn getConcurrency() u32 {
    return c.envoy_dynamic_module_callback_get_concurrency();
}

pub fn getRequestHeader(envoy_ptr: FilterEnvoyPtr, key: []const u8) ?[]const u8 {
    var out: EnvoyBuffer = undefined;
    const ok = c.envoy_dynamic_module_callback_http_get_header(
        envoy_ptr,
        HeaderTypeRequestHeader,
        .{ .ptr = key.ptr, .length = key.len },
        &out,
        0,    // index: get first value
        null, // optional_value_count: don't need count
    );
    if (!ok or out.length == 0) return null;
    return @as([*]const u8, @ptrCast(out.ptr))[0..out.length];
}

pub fn getResponseHeader(envoy_ptr: FilterEnvoyPtr, key: []const u8) ?[]const u8 {
    var out: EnvoyBuffer = undefined;
    const ok = c.envoy_dynamic_module_callback_http_get_header(
        envoy_ptr,
        HeaderTypeResponseHeader,
        .{ .ptr = key.ptr, .length = key.len },
        &out,
        0,    // index: get first value
        null, // optional_value_count: don't need count
    );
    if (!ok or out.length == 0) return null;
    return @as([*]const u8, @ptrCast(out.ptr))[0..out.length];
}

pub fn setRequestHeader(envoy_ptr: FilterEnvoyPtr, key: []const u8, value: []const u8) void {
    _ = c.envoy_dynamic_module_callback_http_set_header(
        envoy_ptr,
        HeaderTypeRequestHeader,
        .{ .ptr = key.ptr, .length = key.len },
        .{ .ptr = value.ptr, .length = value.len },
    );
}

pub fn setResponseHeader(envoy_ptr: FilterEnvoyPtr, key: []const u8, value: []const u8) void {
    _ = c.envoy_dynamic_module_callback_http_set_header(
        envoy_ptr,
        HeaderTypeResponseHeader,
        .{ .ptr = key.ptr, .length = key.len },
        .{ .ptr = value.ptr, .length = value.len },
    );
}

pub fn removeRequestHeader(envoy_ptr: FilterEnvoyPtr, key: []const u8) void {
    _ = c.envoy_dynamic_module_callback_http_remove_header(
        envoy_ptr,
        HeaderTypeRequestHeader,
        .{ .ptr = key.ptr, .length = key.len },
    );
}

pub fn removeResponseHeader(envoy_ptr: FilterEnvoyPtr, key: []const u8) void {
    _ = c.envoy_dynamic_module_callback_http_remove_header(
        envoy_ptr,
        HeaderTypeResponseHeader,
        .{ .ptr = key.ptr, .length = key.len },
    );
}

pub const HeaderEntry = struct { key: []const u8, value: []const u8 };

pub fn sendLocalReply(
    envoy_ptr: FilterEnvoyPtr,
    status: u32,
    body: []const u8,
    headers: []const HeaderEntry,
) void {
    var hbuf: [16]ModuleHttpHeader = undefined;
    const n = @min(headers.len, hbuf.len);
    for (headers[0..n], 0..) |h, i| {
        hbuf[i] = .{
            .key_ptr = h.key.ptr,
            .key_length = h.key.len,
            .value_ptr = h.value.ptr,
            .value_length = h.value.len,
        };
    }
    const details_str = "via_zig_sdk";
    c.envoy_dynamic_module_callback_http_send_response(
        envoy_ptr,
        status,
        if (n > 0) &hbuf else null,
        n,
        .{ .ptr = body.ptr, .length = body.len },
        .{ .ptr = details_str.ptr, .length = details_str.len },
    );
    // Must call continue_decoding after send_response so Envoy flushes the
    // local reply and completes the stream cleanly.
    c.envoy_dynamic_module_callback_http_filter_continue_decoding(envoy_ptr);
}

pub fn continueDecoding(envoy_ptr: FilterEnvoyPtr) void {
    c.envoy_dynamic_module_callback_http_filter_continue_decoding(envoy_ptr);
}

pub fn continueEncoding(envoy_ptr: FilterEnvoyPtr) void {
    c.envoy_dynamic_module_callback_http_filter_continue_encoding(envoy_ptr);
}

/// Raw scheduler functions (used internally by registry.zig for deferred local reply).
pub fn newSchedulerRaw(envoy_ptr: FilterEnvoyPtr) SchedulerPtr {
    return c.envoy_dynamic_module_callback_http_filter_scheduler_new(envoy_ptr);
}
pub fn deleteSchedulerRaw(ptr: SchedulerPtr) void {
    c.envoy_dynamic_module_callback_http_filter_scheduler_delete(ptr);
}
pub fn commitSchedulerRaw(ptr: SchedulerPtr, event_id: u64) void {
    c.envoy_dynamic_module_callback_http_filter_scheduler_commit(ptr, event_id);
}

/// Allocator helpers for heap objects in the background reply thread.
pub fn gpa_alloc(comptime T: type) !*T {
    return std.heap.c_allocator.create(T);
}
pub fn gpa_free(ptr: anytype) void {
    std.heap.c_allocator.destroy(ptr);
}

/// sendLocalReplyDirect: fallback direct call (only use outside filter callbacks).
pub fn sendLocalReplyDirect(envoy_ptr: FilterEnvoyPtr, status: u32, body: []const u8) void {
    const details = "via_zig_sdk";
    c.envoy_dynamic_module_callback_http_send_response(
        envoy_ptr,
        status,
        null, 0,
        .{ .ptr = body.ptr, .length = body.len },
        .{ .ptr = details.ptr, .length = details.len },
    );
}

/// Scheduler wraps the Envoy scheduler for scheduling work back on the worker thread.
pub const Scheduler = struct {
    ptr: SchedulerPtr,

    pub fn commit(self: Scheduler, event_id: u64) void {
        c.envoy_dynamic_module_callback_http_filter_scheduler_commit(self.ptr, event_id);
    }

    pub fn deinit(self: Scheduler) void {
        c.envoy_dynamic_module_callback_http_filter_scheduler_delete(self.ptr);
    }
};

pub fn newScheduler(envoy_ptr: FilterEnvoyPtr) Scheduler {
    return .{ .ptr = c.envoy_dynamic_module_callback_http_filter_scheduler_new(envoy_ptr) };
}
