// Package envoy: Zig SDK for Envoy dynamic module HTTP filters.
//
// USAGE
//
//   const envoy = @import("envoy");
//
//   // In your main.zig - declare filter types and generate ABI hooks:
//   comptime { envoy.makeAbiHooks(.{MyFilterConfig}); }
//
//   const MyFilterConfig = struct {
//       pub const filter_name = "my-filter";  // matches envoy.yaml filter_name
//
//       pub fn init(raw: []const u8, allocator: std.mem.Allocator) !MyFilterConfig {
//           _ = raw; _ = allocator; return .{};
//       }
//       pub fn deinit(self: *MyFilterConfig, allocator: std.mem.Allocator) void {
//           _ = self; _ = allocator;
//       }
//       pub fn newFilter(self: *const MyFilterConfig, allocator: std.mem.Allocator) !MyFilter {
//           _ = self; _ = allocator; return .{};
//       }
//   };
//
//   const MyFilter = struct {
//       pub fn onRequestHeaders(self: *MyFilter, ctx: *envoy.RequestContext) envoy.HeadersAction {
//           _ = self;
//           ctx.setRequestHeader("x-hello", "from-zig");
//           return .Continue;
//       }
//   };
//
// BUILD
//
//   zig build
//   # output: zig-out/lib/libmy-filter.dylib (macOS) or .so (Linux)
//
//   ENVOY_DYNAMIC_MODULES_SEARCH_PATH=zig-out/lib \
//   envoy -c envoy.yaml

pub const RequestContext  = @import("http.zig").RequestContext;
pub const ResponseContext = @import("http.zig").ResponseContext;
pub const HeadersAction   = @import("http.zig").HeadersAction;
pub const BodyAction      = @import("http.zig").BodyAction;
pub const TrailersAction  = @import("http.zig").TrailersAction;
pub const log             = @import("log.zig");
pub const Group           = @import("group.zig").Group;
pub const StopFlag        = @import("group.zig").StopFlag;

/// makeAbiHooks generates all Envoy ABI export fn symbols for the given filter types.
/// Call this from a comptime block in your main.zig:
///
///   comptime { envoy.makeAbiHooks(.{MyFilterConfig}); }
///
/// `filters` is a tuple of FilterConfig types. Each must have:
///   pub const filter_name: []const u8
///   pub fn init(raw: []const u8, alloc: Allocator) !Self
///   pub fn deinit(self: *Self, alloc: Allocator) void
///   pub fn newFilter(self: *const Self, alloc: Allocator) !Filter
pub const makeAbiHooks = @import("registry.zig").makeAbiHooks;
