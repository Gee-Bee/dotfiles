# Generate freellmapi declarative config from the YAML provider secrets file.
# Usage: freellmapi-config.sh <keys.yaml> <out.json> <env.file> <admin_pass.file>
keys_yaml=$1
out_json=$2
env_file=$3
admin_pass_file=$4

umask 077

state_dir="$(dirname "$out_json")"
if [ ! -r "$keys_yaml" ]; then
  echo "freellmapi-config: cannot read keys file: $keys_yaml" >&2
  exit 1
fi

mkdir -p "$state_dir"
chmod 700 "$state_dir"

tmp_json=""
trap 'rm -f "$tmp_json"' EXIT

if [ ! -s "$env_file" ]; then
  printf 'ENCRYPTION_KEY=%s\n' "$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')" > "$env_file"
fi
chmod 600 "$env_file"

if [ ! -s "$admin_pass_file" ]; then
  printf '%s\n' "$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')" > "$admin_pass_file"
fi
chmod 600 "$admin_pass_file"

tmp_json="$(mktemp "$state_dir/.freellmapi-config.XXXXXX")"
# 0644 lets the container's non-root node user read the :ro bind mount; parent dir stays 0700.
chmod 644 "$tmp_json"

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
          # Seed enabled:false so applyKeylessDefaults does not enable keyless providers before first catalog sync (existing DB rows with label='' need a volume reset once).
          $keyless[] as $p
          | select(($user_keys | any(.platform == $p)) | not)
          | { platform: $p, label: "disabled", enabled: false }
        ]
      }
    ' > "$tmp_json"

mv -f "$tmp_json" "$out_json"
