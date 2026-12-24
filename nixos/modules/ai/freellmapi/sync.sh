# Reconcile a running freellmapi instance after start: wait for /api/ping, export the client api-key file for local harnesses, and delete stale sync:* rows removed from ai-keys.yaml.
# Usage: freellmapi-sync.sh <base_url_without_v1> <admin_pass.file> <api_key_out.file> <config.json>
base="${1%/}"
admin_pass=$2
api_key_out=$3
config_json=$4

tmpdir=""
tmp_key=""
removed=0
trap '[ -z "$tmpdir" ] || rm -rf "$tmpdir"; [ -z "$tmp_key" ] || rm -f "$tmp_key"' EXIT

fail() {
  echo "freellmapi-sync: $*" >&2
  exit 1
}

http_ok() {
  local what=$1 out=$2 status
  shift 2
  status="$(curl -sS -o "$out" -w '%{http_code}' "$@")" || fail "$what request failed"
  if [ "$status" -eq 401 ] && [ "$what" = "login" ]; then
    fail "login failed with HTTP 401 (existing database may have a manually created admin account)"
  fi
  [ "$status" -eq 200 ] || fail "$what failed with HTTP $status"
}

# Readiness gate: freellmapi-proxy starts on first connection, so wait for the backend before returning.
wait_for_gateway() {
  for _attempt in {1..60}; do
    if curl -fs -o /dev/null --max-time 2 "$base/api/ping"; then
      return 0
    fi
    sleep 1
  done
  fail "gateway did not answer $base/api/ping after 60 attempts"
}

login() {
  local login_body="$tmpdir/login.json"
  local login_resp="$tmpdir/login-response.json"
  jq -n --rawfile pw "$admin_pass" \
    '{email: "admin@example.com", password: ($pw | rtrimstr("\n"))}' > "$login_body"
  chmod 600 "$login_body"
  http_ok login "$login_resp" \
    -H 'Content-Type: application/json' \
    --data-binary "@$login_body" \
    "$base/api/auth/login"

  jq -er 'if (.token // "") != "" then "Authorization: Bearer \(.token)" else empty end' \
    "$login_resp" > "$tmpdir/auth.hdr" || fail "login response has no token"
  chmod 600 "$tmpdir/auth.hdr"
}

# Export the unified key: freellmapi auto-generates unified_api_key and has no setter API.
write_client_api_key() {
  local api_resp="$tmpdir/api-key.json"
  local out_dir
  out_dir="$(dirname "$api_key_out")"
  http_ok "API key" "$api_resp" \
    -H "@$tmpdir/auth.hdr" \
    "$base/api/settings/api-key"

  mkdir -p "$out_dir"
  chmod 700 "$out_dir"
  tmp_key="$(mktemp "$out_dir/.api-key.XXXXXX")"
  jq -er '.apiKey' "$api_resp" > "$tmp_key" \
    || fail "API key response has no apiKey"
  chmod 600 "$tmp_key"
  mv -f "$tmp_key" "$api_key_out"
  tmp_key=""
}

# FREEAPI_CONFIG_PATH only upserts keys, so delete removed YAML keys here; "disabled" and manual/custom UI rows stay untouched.
delete_stale_sync_keys() {
  local remote_keys="$tmpdir/remote-keys.json"
  local stale_ids id
  http_ok "keys list" "$remote_keys" \
    -H "@$tmpdir/auth.hdr" \
    "$base/api/keys"

  stale_ids="$(jq -r --slurpfile cfg "$config_json" '
    ($cfg[0].keys // []
      | map(select((.label // "") | startswith("sync:")) | [.platform, .label])) as $keep
    | .[]
    | select((.label // "") | startswith("sync:"))
    | select(.baseUrl == null)
    | select(([.platform, .label] as $id | ($keep | any(. == $id))) | not)
    | .id
  ' "$remote_keys")"

  while IFS= read -r id; do
    [ -n "$id" ] || continue
    http_ok "delete key $id" "$tmpdir/delete-$id.json" \
      -X DELETE \
      -H "@$tmpdir/auth.hdr" \
      "$base/api/keys/$id"
    removed=$((removed + 1))
  done <<< "$stale_ids"
}

main() {
  umask 077
  tmpdir="$(mktemp -d)"
  wait_for_gateway
  login
  write_client_api_key
  delete_stale_sync_keys
  echo "freellmapi-sync: updated (removed=$removed)"
}

main "$@"
