set -euo pipefail

binary=$1
version=$2
if curl --noproxy '*' --silent --output /dev/null --max-time 1 "http://127.0.0.1:4102/"; then
  echo "Port 4102 is already in use" >&2
  exit 1
fi
check_dir=$(mktemp -d)
trap 'rm -rf "$check_dir"' EXIT
export BACKPLANE_HOST_AGENT_CONFIG="$check_dir/host_agent.toml"
cat > "$BACKPLANE_HOST_AGENT_CONFIG" <<'TOML'
[agent]
host_id = "package-check"
machine_name = "package-check"
hub_url = "http://127.0.0.1:1"
token = "package-check"
http_bind = "127.0.0.1"
http_port = 4102
TOML

"$binary" version | grep -F "host_agent $version"
HOME="$check_dir" "$binary" start > "$check_dir/start.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" || true; rm -rf "$check_dir"' EXIT
for _ in {1..30}; do
  if ! kill -0 "$pid" 2>/dev/null; then break; fi
  if curl --noproxy '*' --silent --show-error --fail-with-body --max-time 2 http://127.0.0.1:4102/mcp \
    -H 'content-type: application/json' -H 'accept: application/json, text/event-stream' \
    --data '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"package-check","version":"1"}}}' \
    > "$check_dir/response" 2> "$check_dir/curl.log" &&
    jq -e --arg version "$version" '.id == 1 and .result.serverInfo.version == $version' "$check_dir/response" > /dev/null; then
    exit 0
  fi
  sleep 1
done
cat "$check_dir/start.log" >&2
if test -f "$check_dir/curl.log"; then cat "$check_dir/curl.log" >&2; fi
if test -f "$check_dir/response"; then head -c 500 "$check_dir/response" >&2; fi
exit 1
