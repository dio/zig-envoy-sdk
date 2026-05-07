# zig-envoy-sdk

A Zig SDK for writing [Envoy dynamic module](https://www.envoyproxy.io/docs/envoy/latest/intro/arch_overview/advanced/dynamic_modules) HTTP filters.

Same C ABI as the Go/Rust SDKs. No CGO, no runtime — just a shared library Envoy dlopen()s directly.

## Requirements

- Zig 0.16.0
- Envoy 1.37.1+ (built with dynamic module support)
- macOS or Linux (aarch64 / amd64)

## Quick start

### 1. Add the SDK as a dependency

In your `build.zig.zon`:

```zig
.dependencies = .{
    .envoy = .{
        .path = "../zig-envoy-sdk",  // or use .url + .hash for a fetched dep
    },
},
```

In your `build.zig`:

```zig
const envoy_dep = b.dependency("envoy", .{ .target = target, .optimize = optimize });
const lib = b.addSharedLibrary(.{ .name = "myfilter", ... });
lib.root_module.addImport("envoy", envoy_dep.module("envoy"));
lib.addIncludePath(envoy_dep.path("src/abi"));
```

### 2. Write a filter

```zig
const std = @import("std");
const envoy = @import("envoy");

// Register all filters at compile time
comptime { envoy.makeAbiHooks(.{HelloConfig}); }

const HelloConfig = struct {
    pub const filter_name = "hello";

    pub fn init(raw: []const u8, allocator: std.mem.Allocator) !HelloConfig {
        _ = raw; _ = allocator;
        return .{};
    }
    pub fn deinit(self: *HelloConfig, allocator: std.mem.Allocator) void {
        _ = self; _ = allocator;
    }
    pub fn newFilter(self: *const HelloConfig, allocator: std.mem.Allocator) !HelloFilter {
        _ = self; _ = allocator;
        return .{};
    }
};

const HelloFilter = struct {
    pub fn onRequestHeaders(self: *HelloFilter, ctx: *envoy.RequestContext) envoy.HeadersAction {
        _ = self;
        ctx.setRequestHeader("x-hello", "from-zig");
        return .Continue;
    }
};
```

### 3. Build

```sh
zig build
# macOS: symlink .dylib -> .so for Envoy's dlopen
cd zig-out/lib && ln -sf libhello.dylib libhello.so
```

### 4. Wire into Envoy

```yaml
http_filters:
- name: hello
  typed_config:
    "@type": type.googleapis.com/envoy.extensions.filters.http.dynamic_modules.v3.DynamicModuleFilter
    dynamic_module_config:
      name: hello
    filter_name: hello
    filter_config:
      "@type": type.googleapis.com/google.protobuf.StringValue
      value: '{}'   # passed to HelloConfig.init as raw []const u8
```

```sh
ENVOY_DYNAMIC_MODULES_SEARCH_PATH=/path/to/zig-out/lib envoy -c envoy.yaml
```

## API

### Filter lifecycle

```
FilterConfig.init(raw, allocator)    called once at startup with the filter_config string
FilterConfig.newFilter(allocator)    called per-request to create a filter instance
FilterFilter.onRequestHeaders(ctx)   called when request headers arrive
FilterFilter.onResponseHeaders(ctx)  called when response headers arrive
FilterFilter.onRequestBody(ctx, eos) called for request body chunks
FilterFilter.onStreamComplete()      called when the stream ends
```

All methods are optional except `onRequestHeaders` (default: passthrough).

### RequestContext

```zig
ctx.requestHeader("x-foo")               // ?[]const u8
ctx.setRequestHeader("x-foo", "bar")
ctx.removeRequestHeader("x-foo")
ctx.sendLocalReply(401, "body text", &.{})  // sends reply, return .StopIteration after
```

### ResponseContext

```zig
ctx.responseHeader("content-type")        // ?[]const u8
ctx.setResponseHeader("x-served-by", "zig")
ctx.removeResponseHeader("x-foo")
```

### HeadersAction / BodyAction

```zig
return .Continue        // pass through
return .StopIteration   // pause filter chain (use with sendLocalReply)
```

### sendLocalReply

Call from `onRequestHeaders`, then return `.StopIteration`. The SDK schedules the response on Envoy's event loop via the scheduler API:

```zig
pub fn onRequestHeaders(self: *AuthFilter, ctx: *envoy.RequestContext) envoy.HeadersAction {
    const key = ctx.requestHeader("x-api-key") orelse {
        ctx.sendLocalReply(401, "missing x-api-key", &.{});
        return .StopIteration;
    };
    _ = key;
    return .Continue;
}
```

## Examples

### hello — header injection

Injects `x-hello: from-zig` on every request.

```sh
cd examples/hello && zig build
```

See `examples/hello/src/main.zig` and `examples/hello/envoy.yaml`.

### auth — API key authentication

Reads `x-api-key` header, rejects with 401/403, injects `x-user-id` for valid keys.
Config: `{"allowed_keys":["key-admin","key-readonly"]}`.

```sh
cd examples/auth && zig build
```

See `examples/auth/src/main.zig` and `examples/auth/envoy.yaml`.

## End-to-end test

Requires Envoy 1.37.1 via [boe](https://github.com/dio/boe) and Go (for the echo upstream).

```sh
zig build
cd zig-out/lib && ln -sf libhello.dylib libhello.so && ln -sf libauth.dylib libauth.so
bash e2e/run.sh
```

Expected output:

```
PASS: ABI symbols present in libhello.dylib
PASS: ABI symbols present in libauth.dylib
PASS: echo server up
PASS: Envoy hello up
PASS: x-hello=from-zig
PASS: Envoy auth up
PASS: missing key -> 401
PASS: bad key -> 403
PASS: valid key -> x-user-id=key-admin
=== ALL TESTS PASSED ===
```

## Known pitfalls

**abi.h must match Envoy exactly.** The vendored `src/abi/abi.h` is pinned to Envoy 1.37.1. If you upgrade Envoy, re-vendor the header. A wrong signature (even extra/missing args) causes a SIGSEGV in `FilterManager::decodeHeaders` — the crash is silent and the fault address looks like a small integer (e.g. `0x43`).

**macOS: `.so` symlink required.** Envoy's dlopen looks for `.so`. After each build:
```sh
cd zig-out/lib && ln -sf libXXX.dylib libXXX.so
```

**Scheduler creation timing.** Never call `scheduler_new` inside `on_http_filter_new` — the filter is not yet fully registered in Envoy's FilterManager. The SDK handles this automatically; filter authors just call `ctx.sendLocalReply()` and return `.StopIteration`.

## Why Zig?

- Single static binary with no CGO or Go runtime overhead
- Cross-compile to linux/amd64 + linux/arm64 from macOS: `zig build -Dtarget=x86_64-linux`
- ~1.8MB `.so` vs ~10MB for Go equivalent
- Same C ABI — drop-in replacement for Go or Rust dynamic modules
