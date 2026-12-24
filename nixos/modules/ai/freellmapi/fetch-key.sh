# Fetch the freellmapi unified API key from a running instance and write it to a file.
# Usage: freellmapi-fetch-key.sh <base_url_without_v1> <admin_pass.file> <api_key_out.file>
base="${1%/}"
admin_pass=$2
api_key_out=$3

umask 077

fail() {
  echo "freellmapi-fetch-key: $*" >&2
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

tmpdir="$(mktemp -d)"
tmp_key=""
trap 'rm -rf "$tmpdir"; rm -f "$tmp_key"' EXIT

ready=0
for _attempt in {1..60}; do
  if curl -fs -o /dev/null --max-time 2 "$base/api/ping"; then
    ready=1
    break
  fi
  sleep 1
done
[ "$ready" -eq 1 ] || fail "gateway did not answer $base/api/ping after 60 attempts"

login_body="$tmpdir/login.json"
login_resp="$tmpdir/login-response.json"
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

api_resp="$tmpdir/api-key.json"
http_ok "API key" "$api_resp" \
  -H "@$tmpdir/auth.hdr" \
  "$base/api/settings/api-key"

out_dir="$(dirname "$api_key_out")"
mkdir -p "$out_dir"
chmod 700 "$out_dir"
tmp_key="$(mktemp "$out_dir/.api-key.XXXXXX")"
jq -er '.apiKey' "$api_resp" > "$tmp_key" \
  || fail "API key response has no apiKey"
chmod 600 "$tmp_key"
mv -f "$tmp_key" "$api_key_out"

echo "freellmapi-fetch-key: updated"
