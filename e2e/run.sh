#!/usr/bin/env bash
# e2e test for zig-envoy-sdk
# Usage: ./run.sh
# Requires: Envoy 1.37.1 via boe, Go (for echo server)

set -euo pipefail

SDK_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ENVOY="${ENVOY_BIN:-$HOME/.local/share/boe/envoy-versions/1.37.1/bin/envoy}"
LIBDIR="$SDK_DIR/zig-out/lib"

die() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "PASS: $*"; }

cleanup() {
    kill "$ECHO_PID" 2>/dev/null || true
    kill "$ENVOY_HELLO_PID" 2>/dev/null || true
    kill "$ENVOY_AUTH_PID" 2>/dev/null || true
    sleep 0.3
}
trap cleanup EXIT

echo "=== zig-envoy-sdk e2e ==="

# 0. Check prerequisites
[[ -f "$ENVOY" ]] || die "Envoy not found at $ENVOY (set ENVOY_BIN or install via boe)"
[[ -f "$LIBDIR/libhello.dylib" ]] || die "Run 'zig build' first"
[[ -f "$LIBDIR/libauth.dylib" ]]  || die "Run 'zig build' first"

# 1. Verify ABI symbols
echo "--- checking ABI symbols ---"
nm -gU "$LIBDIR/libhello.dylib" | grep -q "envoy_dynamic_module_on_program_init" \
    || die "libhello.dylib missing envoy_dynamic_module_on_program_init"
nm -gU "$LIBDIR/libhello.dylib" | grep -q "envoy_dynamic_module_on_http_filter_request_headers" \
    || die "libhello.dylib missing request_headers hook"
pass "ABI symbols present in libhello.dylib"

nm -gU "$LIBDIR/libauth.dylib" | grep -q "envoy_dynamic_module_on_program_init" \
    || die "libauth.dylib missing envoy_dynamic_module_on_program_init"
pass "ABI symbols present in libauth.dylib"

# 2. Start echo upstream
echo "--- starting echo server :9999 ---"
cd "$SDK_DIR/e2e/echo" && go run main.go &
ECHO_PID=$!
sleep 0.5
curl -sf http://127.0.0.1:9999/ > /dev/null || die "echo server not responding"
pass "echo server up"

# 3. Start Envoy for hello filter on :10000
echo "--- starting Envoy hello :10000 ---"
ENVOY_DYNAMIC_MODULES_SEARCH_PATH="$LIBDIR" \
    "$ENVOY" -c "$SDK_DIR/e2e/hello/envoy.yaml" --log-level warning &
ENVOY_HELLO_PID=$!
sleep 1.5
curl -sf http://127.0.0.1:10000/ > /dev/null 2>&1 || die "Envoy hello not responding"
pass "Envoy hello up"

# 4. Test hello filter: x-hello header injected
echo "--- testing hello filter ---"
RESPONSE=$(curl -sf http://127.0.0.1:10000/)
echo "$RESPONSE" | python3 -c "
import json,sys
d = json.load(sys.stdin)
h = {k.lower(): v for k,v in d['headers'].items()}
xhello = h.get('x-hello','')
if xhello != 'from-zig':
    print(f'FAIL: expected x-hello=from-zig, got x-hello={xhello!r}')
    sys.exit(1)
print(f'PASS: x-hello={xhello}')
"

# 5. Start Envoy for auth filter on :10001
echo "--- starting Envoy auth :10001 ---"
ENVOY_DYNAMIC_MODULES_SEARCH_PATH="$LIBDIR" \
    "$ENVOY" -c "$SDK_DIR/e2e/auth/envoy.yaml" --log-level warning &
ENVOY_AUTH_PID=$!
sleep 2.0
# Retry up to 5 times waiting for Envoy to accept connections
for i in $(seq 1 5); do
    STATUS=$(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:10001/ 2>/dev/null)
    [[ "$STATUS" == "401" ]] && break
    sleep 0.5
done
[[ "$STATUS" == "401" ]] || die "Envoy auth not responding or not returning 401 (got $STATUS)"
pass "Envoy auth up"

# 6. Test auth filter: missing key -> 401
echo "--- testing auth filter ---"
STATUS=$(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:10001/)
[[ "$STATUS" == "401" ]] || die "expected 401 for missing key, got $STATUS"
pass "missing key -> 401"

# 7. Bad key -> 403
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -H "x-api-key: bad-key" http://127.0.0.1:10001/)
[[ "$STATUS" == "403" ]] || die "expected 403 for bad key, got $STATUS"
pass "bad key -> 403"

# 8. Valid key -> 200 + x-user-id injected
RESPONSE=$(curl -sf -H "x-api-key: key-admin" http://127.0.0.1:10001/)
echo "$RESPONSE" | python3 -c "
import json,sys
d = json.load(sys.stdin)
h = {k.lower(): v for k,v in d['headers'].items()}
uid = h.get('x-user-id','')
key = h.get('x-api-key','')
if uid != 'key-admin':
    print(f'FAIL: expected x-user-id=key-admin, got {uid!r}')
    sys.exit(1)
print(f'PASS: valid key -> x-user-id={uid}')
"

echo ""
echo "=== ALL TESTS PASSED ==="
