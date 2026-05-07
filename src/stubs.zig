// stubs.zig: no-op stubs for all Envoy dynamic module ABI hooks that
// zig-envoy-sdk does not implement (network filter, listener filter,
// access logger, bootstrap extension, UDP, HTTP callouts).
//
// Envoy requires ALL hooks to be resolvable at .so load time.
// These stubs satisfy the symbol requirement without doing anything.
//
// Include from makeAbiHooks() via comptime reference.

// ---- Types needed for stub signatures ----
// (raw C ints / pointers, no need to import full abi.zig)
const anyptr   = ?*anyopaque;
const ConfigEvPtr = ?*anyopaque;  // filter_config_envoy_ptr
const ConfigMPtr  = ?*const anyopaque;  // filter_config_module_ptr
const FilterEvPtr = ?*anyopaque;
const FilterMPtr  = ?*const anyopaque;

// ---- HTTP callout stubs ----

export fn envoy_dynamic_module_on_http_filter_http_callout_done(
    _: FilterEvPtr, _: FilterMPtr, _: u64, _: c_int, _: anyptr, _: usize, _: anyptr, _: usize,
) void {}

export fn envoy_dynamic_module_on_http_filter_http_stream_headers(
    _: FilterEvPtr, _: FilterMPtr, _: u64, _: anyptr, _: usize, _: bool,
) void {}

export fn envoy_dynamic_module_on_http_filter_http_stream_data(
    _: FilterEvPtr, _: FilterMPtr, _: u64, _: anyptr, _: usize, _: bool,
) void {}

export fn envoy_dynamic_module_on_http_filter_http_stream_trailers(
    _: FilterEvPtr, _: FilterMPtr, _: u64, _: anyptr, _: usize,
) void {}

export fn envoy_dynamic_module_on_http_filter_http_stream_complete(
    _: FilterEvPtr, _: FilterMPtr, _: u64,
) void {}

export fn envoy_dynamic_module_on_http_filter_http_stream_reset(
    _: FilterEvPtr, _: FilterMPtr, _: u64, _: c_int,
) void {}

export fn envoy_dynamic_module_on_http_filter_config_scheduled(
    _: ConfigEvPtr, _: ConfigMPtr, _: u64,
) void {}

export fn envoy_dynamic_module_on_http_filter_config_http_callout_done(
    _: ConfigEvPtr, _: ConfigMPtr, _: u64, _: c_int, _: anyptr, _: usize, _: anyptr, _: usize,
) void {}

export fn envoy_dynamic_module_on_http_filter_config_http_stream_headers(
    _: ConfigEvPtr, _: ConfigMPtr, _: u64, _: anyptr, _: usize, _: bool,
) void {}

export fn envoy_dynamic_module_on_http_filter_config_http_stream_data(
    _: ConfigEvPtr, _: ConfigMPtr, _: u64, _: anyptr, _: usize, _: bool,
) void {}

export fn envoy_dynamic_module_on_http_filter_config_http_stream_trailers(
    _: ConfigEvPtr, _: ConfigMPtr, _: u64, _: anyptr, _: usize,
) void {}

export fn envoy_dynamic_module_on_http_filter_config_http_stream_complete(
    _: ConfigEvPtr, _: ConfigMPtr, _: u64,
) void {}

export fn envoy_dynamic_module_on_http_filter_config_http_stream_reset(
    _: ConfigEvPtr, _: ConfigMPtr, _: u64, _: c_int,
) void {}

export fn envoy_dynamic_module_on_http_filter_downstream_above_write_buffer_high_watermark(
    _: FilterEvPtr, _: FilterMPtr,
) void {}

export fn envoy_dynamic_module_on_http_filter_downstream_below_write_buffer_low_watermark(
    _: FilterEvPtr, _: FilterMPtr,
) void {}

export fn envoy_dynamic_module_on_http_filter_local_reply(
    _: FilterEvPtr, _: FilterMPtr,
) c_int { return 0; }

// ---- Network filter stubs ----

export fn envoy_dynamic_module_on_network_filter_config_new(
    _: anyptr, _: anyptr, _: anyptr,
) anyptr { return null; }

export fn envoy_dynamic_module_on_network_filter_config_destroy(_: anyptr) void {}

export fn envoy_dynamic_module_on_network_filter_new_connection(
    _: anyptr, _: anyptr,
) anyptr { return null; }

export fn envoy_dynamic_module_on_network_filter_write(_: anyptr, _: anyptr, _: bool) c_int { return 0; }
export fn envoy_dynamic_module_on_network_filter_event(_: anyptr, _: anyptr, _: c_int) void {}
export fn envoy_dynamic_module_on_network_filter_destroy(_: anyptr) void {}
export fn envoy_dynamic_module_on_network_filter_http_callout_done(
    _: anyptr, _: anyptr, _: u64, _: c_int, _: anyptr, _: usize, _: anyptr, _: usize,
) void {}
export fn envoy_dynamic_module_on_network_filter_scheduled(_: anyptr, _: anyptr, _: u64) void {}
export fn envoy_dynamic_module_on_network_filter_config_scheduled(_: anyptr, _: anyptr, _: u64) void {}
export fn envoy_dynamic_module_on_network_filter_above_write_buffer_high_watermark(_: anyptr, _: anyptr) void {}
export fn envoy_dynamic_module_on_network_filter_below_write_buffer_low_watermark(_: anyptr, _: anyptr) void {}

// ---- Access logger stubs ----

export fn envoy_dynamic_module_on_access_logger_config_new(
    _: anyptr, _: anyptr, _: anyptr,
) anyptr { return null; }

export fn envoy_dynamic_module_on_access_logger_config_destroy(_: anyptr) void {}

export fn envoy_dynamic_module_on_access_logger_new(
    _: anyptr, _: anyptr,
) anyptr { return null; }

export fn envoy_dynamic_module_on_access_logger_destroy(_: anyptr) void {}

export fn envoy_dynamic_module_on_access_logger_log(
    _: anyptr, _: anyptr, _: anyptr, _: usize,
) void {}

export fn envoy_dynamic_module_on_access_logger_flush(_: anyptr, _: anyptr) void {}

// ---- Bootstrap extension stubs ----

export fn envoy_dynamic_module_on_bootstrap_extension_config_new(
    _: anyptr, _: anyptr, _: anyptr,
) anyptr { return null; }

export fn envoy_dynamic_module_on_bootstrap_extension_config_destroy(_: anyptr) void {}

export fn envoy_dynamic_module_on_bootstrap_extension_new(
    _: anyptr, _: anyptr,
) anyptr { return null; }

export fn envoy_dynamic_module_on_bootstrap_extension_destroy(_: anyptr) void {}
export fn envoy_dynamic_module_on_bootstrap_extension_server_initialized(_: anyptr, _: anyptr) void {}
export fn envoy_dynamic_module_on_bootstrap_extension_worker_thread_initialized(_: anyptr, _: anyptr) void {}

// ---- Listener filter stubs ----

export fn envoy_dynamic_module_on_listener_filter_config_new(
    _: anyptr, _: anyptr, _: anyptr,
) anyptr { return null; }

export fn envoy_dynamic_module_on_listener_filter_config_destroy(_: anyptr) void {}

export fn envoy_dynamic_module_on_listener_filter_new(
    _: anyptr, _: anyptr,
) anyptr { return null; }

export fn envoy_dynamic_module_on_listener_filter_destroy(_: anyptr) void {}
export fn envoy_dynamic_module_on_listener_filter_on_accept(_: anyptr, _: anyptr) c_int { return 0; }
export fn envoy_dynamic_module_on_listener_filter_on_close(_: anyptr, _: anyptr) void {}
export fn envoy_dynamic_module_on_listener_filter_scheduled(_: anyptr, _: anyptr, _: u64) void {}
export fn envoy_dynamic_module_on_listener_filter_config_scheduled(_: anyptr, _: anyptr, _: u64) void {}

// ---- UDP listener filter stubs ----

export fn envoy_dynamic_module_on_udp_listener_filter_config_new(
    _: anyptr, _: anyptr, _: anyptr,
) anyptr { return null; }

export fn envoy_dynamic_module_on_udp_listener_filter_config_destroy(_: anyptr) void {}

export fn envoy_dynamic_module_on_udp_listener_filter_new(
    _: anyptr, _: anyptr,
) anyptr { return null; }

export fn envoy_dynamic_module_on_udp_listener_filter_destroy(_: anyptr) void {}
export fn envoy_dynamic_module_on_udp_listener_filter_on_data(_: anyptr, _: anyptr, _: anyptr) void {}
