// registry.zig: generates Envoy ABI export fn symbols in the caller's translation unit.
//
// Filter authors call makeAbiHooks() from their main.zig comptime block:
//
//   const sdk = @import("envoy");
//   comptime { sdk.makeAbiHooks(.{MyFilterConfig}); }
//
// filters is a tuple of FilterConfig types, each with:
//   pub const filter_name: []const u8
//   pub fn init(raw: []const u8, alloc: Allocator) !Self
//   pub fn deinit(self: *Self, alloc: Allocator) void
//   pub fn newFilter(self: *const Self, alloc: Allocator) !Filter

const std = @import("std");
const abi = @import("abi.zig");
const http = @import("http.zig");

// ---- Vtable (runtime dispatch, one per registered FilterConfig type) ----

pub const FilterVTable = struct {
    name: []const u8,
    configNew:      *const fn (abi.FilterConfigEnvoyPtr, []const u8, std.mem.Allocator) abi.FilterConfigModulePtr,
    configDestroy:  *const fn (abi.FilterConfigModulePtr, std.mem.Allocator) void,
    filterNew:      *const fn (abi.FilterConfigModulePtr, abi.FilterEnvoyPtr, std.mem.Allocator) abi.FilterModulePtr,
    filterDestroy:  *const fn (abi.FilterModulePtr, std.mem.Allocator) void,
    onRequestHeaders:   ?*const fn (abi.FilterModulePtr, abi.FilterEnvoyPtr, bool, ?*FilterHandle) http.HeadersAction,
    onRequestBody:      ?*const fn (abi.FilterModulePtr, abi.FilterEnvoyPtr, bool) http.BodyAction,
    onRequestTrailers:  ?*const fn (abi.FilterModulePtr, abi.FilterEnvoyPtr) http.TrailersAction,
    onResponseHeaders:  ?*const fn (abi.FilterModulePtr, abi.FilterEnvoyPtr, bool) http.HeadersAction,
    onResponseBody:     ?*const fn (abi.FilterModulePtr, abi.FilterEnvoyPtr, bool) http.BodyAction,
    onResponseTrailers: ?*const fn (abi.FilterModulePtr, abi.FilterEnvoyPtr) http.TrailersAction,
    onStreamComplete:   ?*const fn (abi.FilterModulePtr) void,
};

// ---- FilterHandle: per-request state ----
// Held for the lifetime of the request; passed as filter_module_ptr to Envoy.

pub const MAX_REPLY_HEADERS = 8;
pub const MAX_REPLY_BODY    = 1024;

pub const PendingReply = struct {
    active:   bool = false,
    status:   u32  = 0,
    body:     [MAX_REPLY_BODY]u8 = undefined,
    body_len: usize = 0,
};

pub const FilterHandle = struct {
    vtable:     *const FilterVTable,
    filter_ptr: abi.FilterModulePtr,
    reply:      PendingReply,
    responded:  bool = false,
    scheduler:  abi.SchedulerPtr = null, // set by background thread, freed in on_http_filter_scheduled
};

pub const ConfigHandle = struct {
    vtable:     *const FilterVTable,
    config_ptr: abi.FilterConfigModulePtr,
};

// Use page_allocator directly - maps private anonymous pages, zero overlap
// with Envoy's malloc heap. DebugAllocator and c_allocator both interfere with
// Envoy's libc malloc metadata when doing large allocations (e.g. json parsing).
pub fn gpa() std.mem.Allocator { return std.heap.page_allocator; }

// ---- Comptime vtable construction ----

pub fn makeVTable(comptime FC: type) FilterVTable {
    comptime {
        if (!@hasDecl(FC, "filter_name")) @compileError(@typeName(FC) ++ ": missing pub const filter_name");
        if (!@hasDecl(FC, "init"))        @compileError(@typeName(FC) ++ ": missing pub fn init");
        if (!@hasDecl(FC, "newFilter"))   @compileError(@typeName(FC) ++ ": missing pub fn newFilter");
    }

    const FilterType = blk: {
        const Ret = @typeInfo(@TypeOf(FC.newFilter)).@"fn".return_type orelse
            @compileError(@typeName(FC) ++ ".newFilter missing return type");
        const ri = @typeInfo(Ret);
        break :blk if (ri == .error_union) ri.error_union.payload else Ret;
    };

    const Impl = struct {
        fn configNew(_: abi.FilterConfigEnvoyPtr, raw: []const u8, alloc: std.mem.Allocator) abi.FilterConfigModulePtr {
            const cfg = alloc.create(FC) catch return null;
            cfg.* = FC.init(raw, alloc) catch { alloc.destroy(cfg); return null; };
            return @ptrCast(cfg);
        }
        fn configDestroy(ptr: abi.FilterConfigModulePtr, alloc: std.mem.Allocator) void {
            const cfg: *FC = @ptrCast(@alignCast(@constCast(ptr)));
            if (@hasDecl(FC, "deinit")) cfg.deinit(alloc);
            alloc.destroy(cfg);
        }
        fn filterNew(cfg_ptr: abi.FilterConfigModulePtr, _: abi.FilterEnvoyPtr, alloc: std.mem.Allocator) abi.FilterModulePtr {
            const cfg: *const FC = @ptrCast(@alignCast(cfg_ptr));
            const f = alloc.create(FilterType) catch return null;
            f.* = cfg.newFilter(alloc) catch { alloc.destroy(f); return null; };
            return @ptrCast(f);
        }
        fn filterDestroy(ptr: abi.FilterModulePtr, alloc: std.mem.Allocator) void {
            const f: *FilterType = @ptrCast(@alignCast(@constCast(ptr)));
            if (@hasDecl(FilterType, "deinit")) f.deinit(alloc);
            alloc.destroy(f);
        }
        fn onReqHdr(ptr: abi.FilterModulePtr, ep: abi.FilterEnvoyPtr, _: bool, fh: ?*FilterHandle) http.HeadersAction {
            var ctx = http.RequestContext{ .envoy_ptr = ep, .filter_handle = fh };
            return (@as(*FilterType, @ptrCast(@alignCast(@constCast(ptr))))).onRequestHeaders(&ctx);
        }
        fn onReqBody(ptr: abi.FilterModulePtr, ep: abi.FilterEnvoyPtr, eos: bool) http.BodyAction {
            var ctx = http.RequestContext{ .envoy_ptr = ep };
            return (@as(*FilterType, @ptrCast(@alignCast(@constCast(ptr))))).onRequestBody(&ctx, eos);
        }
        fn onReqTrl(ptr: abi.FilterModulePtr, ep: abi.FilterEnvoyPtr) http.TrailersAction {
            var ctx = http.RequestContext{ .envoy_ptr = ep };
            return (@as(*FilterType, @ptrCast(@alignCast(@constCast(ptr))))).onRequestTrailers(&ctx);
        }
        fn onRespHdr(ptr: abi.FilterModulePtr, ep: abi.FilterEnvoyPtr, _: bool) http.HeadersAction {
            var ctx = http.ResponseContext{ .envoy_ptr = ep };
            return (@as(*FilterType, @ptrCast(@alignCast(@constCast(ptr))))).onResponseHeaders(&ctx);
        }
        fn onRespBody(ptr: abi.FilterModulePtr, ep: abi.FilterEnvoyPtr, eos: bool) http.BodyAction {
            var ctx = http.ResponseContext{ .envoy_ptr = ep };
            return (@as(*FilterType, @ptrCast(@alignCast(@constCast(ptr))))).onResponseBody(&ctx, eos);
        }
        fn onRespTrl(ptr: abi.FilterModulePtr, ep: abi.FilterEnvoyPtr) http.TrailersAction {
            var ctx = http.ResponseContext{ .envoy_ptr = ep };
            return (@as(*FilterType, @ptrCast(@alignCast(@constCast(ptr))))).onResponseTrailers(&ctx);
        }
        fn onComplete(ptr: abi.FilterModulePtr) void {
            (@as(*FilterType, @ptrCast(@alignCast(@constCast(ptr))))).onStreamComplete();
        }
    };

    return .{
        .name          = FC.filter_name,
        .configNew     = Impl.configNew,
        .configDestroy = Impl.configDestroy,
        .filterNew     = Impl.filterNew,
        .filterDestroy = Impl.filterDestroy,
        .onRequestHeaders   = if (@hasDecl(FilterType,"onRequestHeaders"))   @as(?*const fn (abi.FilterModulePtr, abi.FilterEnvoyPtr, bool, ?*FilterHandle) http.HeadersAction, Impl.onReqHdr)  else null,
        .onRequestBody      = if (@hasDecl(FilterType,"onRequestBody"))      Impl.onReqBody else null,
        .onRequestTrailers  = if (@hasDecl(FilterType,"onRequestTrailers"))  Impl.onReqTrl  else null,
        .onResponseHeaders  = if (@hasDecl(FilterType,"onResponseHeaders"))  Impl.onRespHdr else null,
        .onResponseBody     = if (@hasDecl(FilterType,"onResponseBody"))     Impl.onRespBody else null,
        .onResponseTrailers = if (@hasDecl(FilterType,"onResponseTrailers")) Impl.onRespTrl else null,
        .onStreamComplete   = if (@hasDecl(FilterType,"onStreamComplete"))   Impl.onComplete else null,
    };
}

fn findInVtables(vtables: anytype, name: []const u8) ?*const FilterVTable {
    for (vtables) |*vt| {
        if (std.mem.eql(u8, vt.name, name)) return vt;
    }
    return null;
}

// ---- makeAbiHooks: generates export fn symbols in the CALLER's translation unit ----

pub fn makeAbiHooks(comptime filters: anytype) void {
    const fields = @typeInfo(@TypeOf(filters)).@"struct".fields;
    comptime var vtable_arr: [fields.len]FilterVTable = undefined;
    comptime {
        for (fields, 0..) |field, i| {
            vtable_arr[i] = makeVTable(@field(filters, field.name));
        }
    }
    const vtables = vtable_arr;

    const Hooks = struct {

        export fn envoy_dynamic_module_on_program_init() ?[*:0]const u8 {
            return abi.ABI_VERSION;
        }

        export fn envoy_dynamic_module_on_http_filter_config_new(
            ep: abi.FilterConfigEnvoyPtr,
            name: abi.EnvoyBuffer,
            config: abi.EnvoyBuffer,
        ) abi.FilterConfigModulePtr {
            const name_s: []const u8 = if (name.ptr != null) @as([*]const u8, @ptrCast(name.ptr))[0..name.length] else "";
            const cfg_s:  []const u8 = if (config.ptr != null) @as([*]const u8, @ptrCast(config.ptr))[0..config.length] else "";
            const vt = findInVtables(&vtables, name_s) orelse {
                @import("log.zig").err("envoy-sdk: no filter for '{s}'", .{name_s});
                return null;
            };
            const cfg_ptr = vt.configNew(ep, cfg_s, gpa()) orelse return null;
            const h = gpa().create(ConfigHandle) catch return null;
            h.* = .{ .vtable = vt, .config_ptr = cfg_ptr };
            return @ptrCast(h);
        }

        export fn envoy_dynamic_module_on_http_filter_config_destroy(ptr: abi.FilterConfigModulePtr) void {
            if (ptr == null) return;
            const h: *ConfigHandle = @ptrCast(@alignCast(@constCast(ptr)));
            h.vtable.configDestroy(h.config_ptr, gpa());
            gpa().destroy(h);
        }

        export fn envoy_dynamic_module_on_http_filter_per_route_config_new(_: abi.EnvoyBuffer, _: abi.EnvoyBuffer) abi.FilterConfigModulePtr { return null; }
        export fn envoy_dynamic_module_on_http_filter_per_route_config_destroy(_: abi.FilterConfigModulePtr) void {}

        export fn envoy_dynamic_module_on_http_filter_new(
            cfg_ptr: abi.FilterConfigModulePtr,
            ep: abi.FilterEnvoyPtr,
        ) abi.FilterModulePtr {
            if (cfg_ptr == null) return null;
            const ch: *const ConfigHandle = @ptrCast(@alignCast(cfg_ptr));
            const fp = ch.vtable.filterNew(ch.config_ptr, ep, gpa()) orelse return null;

            const fh = gpa().create(FilterHandle) catch {
                ch.vtable.filterDestroy(fp, gpa());
                return null;
            };
            // Do NOT create the scheduler here — the filter is not yet fully
            // registered in Envoy's FilterManager. Creating a scheduler during
            // on_http_filter_new corrupts FilterManager's internal state and
            // causes a SIGSEGV in decodeHeaders. Create lazily in the first
            // callback that needs it (on_http_filter_request_headers).
            fh.* = .{
                .vtable     = ch.vtable,
                .filter_ptr = fp,
                .reply      = .{},
                .scheduler  = null,
            };
            return @ptrCast(fh);
        }

        export fn envoy_dynamic_module_on_http_filter_request_headers(
            ep: abi.FilterEnvoyPtr, mp: abi.FilterModulePtr, eos: bool,
        ) abi.RequestHeadersStatus {
            if (mp == null) return abi.RequestHeadersStatusContinue;
            const fh: *FilterHandle = @ptrCast(@alignCast(@constCast(mp)));

            const ctx = http.RequestContext{ .envoy_ptr = ep, .filter_handle = fh };
            _ = ctx;

            const fn_ptr = fh.vtable.onRequestHeaders orelse return abi.RequestHeadersStatusContinue;
            const action = fn_ptr(fh.filter_ptr, ep, eos, fh);

            // If sendLocalReply was called (fh.reply.active), we must:
            //   1. Create the scheduler HERE (safe — filter is fully active, inside a callback)
            //   2. Spawn a thread that waits briefly then calls scheduler_commit
            //   3. Return StopIteration to suspend the filter chain
            //
            // on_http_filter_scheduled fires on the event loop after dispatching_=0
            // and sends the queued reply + calls continue_decoding safely.
            //
            // IMPORTANT: scheduler_new must NOT be called in on_http_filter_new.
            // Calling it there corrupts FilterManager's internal state (SIGSEGV in
            // decodeHeaders at offset 0x514, fault addr 0x43). Only call it here,
            // after the filter is fully registered and inside a live callback.
            if (fh.reply.active) {
                if (fh.scheduler == null) {
                    fh.scheduler = abi.newSchedulerRaw(ep);
                }
                const sp = fh.scheduler;
                const t = std.Thread.spawn(.{}, struct {
                    fn run(ptr: abi.SchedulerPtr) void {
                        // Sleep 1ms via libc nanosleep to ensure on_http_filter_request_headers
                        // has returned and Envoy's dispatch cycle has unwound.
                        const c = @cImport({ @cInclude("time.h"); });
                        var req = c.struct_timespec{ .tv_sec = 0, .tv_nsec = 1_000_000 };
                        _ = c.nanosleep(&req, null);
                        abi.commitSchedulerRaw(ptr, 0);
                    }
                }.run, .{sp}) catch return abi.RequestHeadersStatusStop;
                t.detach();
                return abi.RequestHeadersStatusStop;
            }

            return @intCast(@intFromEnum(action));
        }

        export fn envoy_dynamic_module_on_http_filter_request_body(
            ep: abi.FilterEnvoyPtr, mp: abi.FilterModulePtr, eos: bool,
        ) abi.RequestBodyStatus {
            if (mp == null) return abi.RequestBodyStatusContinue;
            const fh: *FilterHandle = @ptrCast(@alignCast(@constCast(mp)));
            if (fh.responded) return abi.RequestBodyStatusContinue;

            // POST path: sendLocalReply was called, eos=false on headers, now body arrives.
            if (fh.reply.active) {
                fh.reply.active = false;
                fh.responded = true;
                const reply = fh.reply;
                const c2 = @cImport({ @cInclude("abi.h"); });
                const details = "via_zig_sdk";
                c2.envoy_dynamic_module_callback_http_send_response(
                    ep, reply.status, null, 0,
                    .{ .ptr = reply.body[0..reply.body_len].ptr, .length = reply.body_len },
                    .{ .ptr = details.ptr, .length = details.len },
                );
                c2.envoy_dynamic_module_callback_http_filter_continue_decoding(ep);
                return abi.RequestBodyStatusContinue;
            }

            const fn_ptr = fh.vtable.onRequestBody orelse return abi.RequestBodyStatusContinue;
            return @intCast(@intFromEnum(fn_ptr(fh.filter_ptr, ep, eos)));
        }

        export fn envoy_dynamic_module_on_http_filter_request_trailers(
            ep: abi.FilterEnvoyPtr, mp: abi.FilterModulePtr,
        ) abi.RequestTrailersStatus {
            if (mp == null) return abi.RequestTrailersStatusContinue;
            const fh: *const FilterHandle = @ptrCast(@alignCast(mp));
            const fn_ptr = fh.vtable.onRequestTrailers orelse return abi.RequestTrailersStatusContinue;
            return @intCast(@intFromEnum(fn_ptr(fh.filter_ptr, ep)));
        }

        export fn envoy_dynamic_module_on_http_filter_response_headers(
            ep: abi.FilterEnvoyPtr, mp: abi.FilterModulePtr, eos: bool,
        ) abi.ResponseHeadersStatus {
            if (mp == null) return abi.ResponseHeadersStatusContinue;
            const fh: *const FilterHandle = @ptrCast(@alignCast(mp));
            if (fh.responded) return abi.ResponseHeadersStatusContinue;
            const fn_ptr = fh.vtable.onResponseHeaders orelse return abi.ResponseHeadersStatusContinue;
            return @intCast(@intFromEnum(fn_ptr(fh.filter_ptr, ep, eos)));
        }

        export fn envoy_dynamic_module_on_http_filter_response_body(
            ep: abi.FilterEnvoyPtr, mp: abi.FilterModulePtr, eos: bool,
        ) abi.ResponseBodyStatus {
            if (mp == null) return abi.ResponseBodyStatusContinue;
            const fh: *const FilterHandle = @ptrCast(@alignCast(mp));
            const fn_ptr = fh.vtable.onResponseBody orelse return abi.ResponseBodyStatusContinue;
            return @intCast(@intFromEnum(fn_ptr(fh.filter_ptr, ep, eos)));
        }

        export fn envoy_dynamic_module_on_http_filter_response_trailers(
            ep: abi.FilterEnvoyPtr, mp: abi.FilterModulePtr,
        ) abi.ResponseTrailersStatus {
            if (mp == null) return abi.ResponseTrailersStatusContinue;
            const fh: *const FilterHandle = @ptrCast(@alignCast(mp));
            const fn_ptr = fh.vtable.onResponseTrailers orelse return abi.ResponseTrailersStatusContinue;
            return @intCast(@intFromEnum(fn_ptr(fh.filter_ptr, ep)));
        }

        export fn envoy_dynamic_module_on_http_filter_stream_complete(
            _: abi.FilterEnvoyPtr, mp: abi.FilterModulePtr,
        ) void {
            if (mp == null) return;
            const fh: *const FilterHandle = @ptrCast(@alignCast(mp));
            if (fh.vtable.onStreamComplete) |fn_ptr| fn_ptr(fh.filter_ptr);
        }

        export fn envoy_dynamic_module_on_http_filter_destroy(mp: abi.FilterModulePtr) void {
            if (mp == null) return;
            const fh: *FilterHandle = @ptrCast(@alignCast(@constCast(mp)));
            fh.vtable.filterDestroy(fh.filter_ptr, gpa());
            if (fh.scheduler != null) abi.deleteSchedulerRaw(fh.scheduler);
            gpa().destroy(fh);
        }

        // on_http_filter_scheduled: fires on the event loop AFTER the dispatch cycle.
        // Sends the queued local reply and resumes the filter chain.
        export fn envoy_dynamic_module_on_http_filter_scheduled(
            ep: abi.FilterEnvoyPtr, mp: abi.FilterModulePtr, _: u64,
        ) void {
            if (mp == null) return;
            const fh: *FilterHandle = @ptrCast(@alignCast(@constCast(mp)));
            if (!fh.reply.active) return;
            fh.reply.active = false;
            fh.responded = true;
            if (fh.scheduler != null) {
                abi.deleteSchedulerRaw(fh.scheduler);
                fh.scheduler = null;
            }
            const reply = fh.reply;
            const c2 = @cImport({ @cInclude("abi.h"); });
            const details = "via_zig_sdk";
            // Both send_response and continue_decoding are safe here:
            // we're on the event loop between dispatch cycles (dispatching_=0).
            c2.envoy_dynamic_module_callback_http_send_response(
                ep, reply.status, null, 0,
                .{ .ptr = reply.body[0..reply.body_len].ptr, .length = reply.body_len },
                .{ .ptr = details.ptr, .length = details.len },
            );
            c2.envoy_dynamic_module_callback_http_filter_continue_decoding(ep);
        }
    };

    _ = Hooks;
    _ = @import("stubs.zig");
}
