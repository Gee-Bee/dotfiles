# Prepare per-host freellmapi runtime secrets and the FREEAPI_CONFIG_PATH JSON before container boot.
# Usage: freellmapi-prepare.sh <keys.yaml> <out.json> <env.file> <admin_pass.file>
keys_yaml=$1
out_json=$2
env_file=$3
admin_pass_file=$4

state_dir="$(dirname "$out_json")"
tmp_json=""
trap 'rm -f "$tmp_json"' EXIT

fail() {
  echo "freellmapi-prepare: $*" >&2
  exit 1
}

# Create the per-host secret files once, so each host keeps its own values.
ensure_local_secrets() {
  if [ ! -r "$keys_yaml" ]; then
    fail "cannot read keys file: $keys_yaml"
  fi

  mkdir -p "$state_dir"
  chmod 700 "$state_dir"

  # Per-host secrets stay local instead of in git; generate each one once and reuse it across restarts.
  if [ ! -s "$env_file" ]; then
    local encryption_key
    encryption_key="$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')"
    printf 'ENCRYPTION_KEY=%s\n' "$encryption_key" > "$env_file"
  fi
  chmod 600 "$env_file"

  if [ ! -s "$admin_pass_file" ]; then
    local admin_password
    admin_password="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
    printf '%s\n' "$admin_password" > "$admin_pass_file"
  fi
  chmod 600 "$admin_pass_file"
}

# Convert ai-keys.yaml into the config.json that the container reads through FREEAPI_CONFIG_PATH.
render_config_json() {
  tmp_json="$(mktemp "$state_dir/.freellmapi-config.XXXXXX")"
  # 0644 lets the container's non-root node user (UID 1000) read the :ro bind mount; the 0700 state dir still protects it on the host.
  chmod 644 "$tmp_json"

  # Cloudflare account IDs are numeric; force a string tag so yq keeps them as text for the "<account>:<token>" key.
  yq -o=json '(.cloudflare_accounts[]?.account_id) tag = "!!str"' "$keys_yaml" \
    | jq --rawfile admin_pw "$admin_pass_file" '
        def platform_of($name):
          if $name == "gemini_keys" then "google"
          elif $name == "zai_keys" then "zhipu"
          elif $name == "cloudflare_accounts" then "cloudflare"
          elif ($name | endswith("_keys")) then ($name | rtrimstr("_keys"))
          else null
          end;

        def trim: gsub("^\\s+|\\s+$"; "");

        def values_of($name; $value):
          if $name == "cloudflare_accounts" then
            [ $value[]?
              | (.account_id // "" | tostring | trim) as $account
              | (.api_key // "" | tostring | trim) as $token
              | select($account != "" and $token != "")
              | "\($account):\($token)" ]
          else
            [ $value[]?
              | if type == "string" then . else "" end
              | trim
              | select(length > 0) ]
          end;

        [
          to_entries[]
          | .key as $name
          | (platform_of($name)) as $platform
          | select($platform != null)
          | values_of($name; .value) as $values
          | ($values | to_entries[]
              | {
                  platform: $platform,
                  key: .value,
                  label: "sync:\($platform)-\(.key + 1)",
                  enabled: true
                })
        ] as $user_keys
        | ["aihorde", "aisense", "classifierdev", "halx", "hfspaces", "keenable", "kilo", "ovh", "parallel", "tanod"] as $keyless
        | {
          admin: {
            email: "admin@example.com",
            password: ($admin_pw | rtrimstr("\n"))
          },
          keys: $user_keys + [
            # Seed enabled:false so applyKeylessDefaults does not enable keyless providers before the first catalog sync (existing DB rows with label='' need a volume reset once).
            $keyless[] as $p
            | select(($user_keys | any(.platform == $p)) | not)
            | { platform: $p, label: "disabled", enabled: false }
          ]
        }
      ' > "$tmp_json"

  mv -f "$tmp_json" "$out_json"
}

main() {
  ensure_local_secrets
  render_config_json
}

main "$@"
