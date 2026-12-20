#!/usr/bin/env bash
set -euo pipefail

system_path="${1:-/run/current-system}"
flake_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dry_run_store="${TMPDIR:-/tmp/opencode}/nixroot"

echo "==> Empty-store dry-run for $flake_dir#nixosConfigurations.$(hostname).config.system.build.toplevel"
dry_run_output=$(nix build --store "$dry_run_store" --accept-flake-config --dry-run \
  "$flake_dir#nixosConfigurations.$(hostname).config.system.build.toplevel" 2>&1 || true)

printf '%s\n' "$dry_run_output" | grep -E 'these [0-9]+ derivations will be built|will be downloaded|unpacked' || true
built_count=$(printf '%s\n' "$dry_run_output" | awk '/these [0-9]+ derivations will be built/{print $2}')
echo "Derivations to be built: ${built_count:-0}"

echo ""
echo "==> Duplicated store path size ($system_path)"
nix path-info -rs "$system_path" | awk '
  {
    n = $1
    sub(/^\/nix\/store\/[a-z0-9]+-/, "", n)
    c[n]++
    s[n] = $2
  }
  END {
    for (k in c) if (c[k] > 1) t += s[k] * (c[k] - 1)
    printf "%.2f GiB duplicated\n", t / 2^30
  }
'

echo ""
echo "==> 20 largest paths ($system_path)"
nix path-info -rs "$system_path" | sort -k2 -n | tail -20 | numfmt --field=2 --to=iec
