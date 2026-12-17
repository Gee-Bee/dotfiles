#!/usr/bin/env bash
# ai-bench: speed + basic tool-call check for every model the LiteLLM gateway serves.
# Usage: bash ai-bench.sh [runs=5] [max_time_s=90]     e.g.  bash ai-bench.sh | wl-copy
# Models are read from /v1/models, so new or removed models need no edits here.
# Cost: (runs + 2) requests per model; keys are never printed; progress goes to stderr.
set -u
runs=${1:-5}
max_time=${2:-90}
key_file=${AI_BENCH_KEY_FILE:-$HOME/src/.dotfiles/litellm-master-key}
base=${AI_BENCH_URL:-http://127.0.0.1:4000/v1}
mk=$(cat "$key_file") || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

auth=(-H "Authorization: Bearer $mk" -H 'Content-Type: application/json')

# The first call also wakes the socket-activated gateway (cold start takes ~20 s).
echo "listing models (wakes the gateway)..." >&2
models=$(curl -sS --max-time 150 -H "Authorization: Bearer $mk" "$base/models" | jq -r '.data[].id' | sort) || exit 1
[ -n "$models" ] || { echo "no models returned by $base/models" >&2; exit 1; }

bench_one() {
  local m=$1 f="$tmp/${1//\//_}" i line rc ok=0 res
  : > "$f.lat"
  # Latency: streaming request, like OpenCode. Columns: http ttfb total curl_rc.
  for i in $(seq "$runs"); do
    line=$(curl -sS -N --max-time "$max_time" -o /dev/null -w '%{http_code} %{time_starttransfer} %{time_total}' \
      "${auth[@]}" "$base/chat/completions" \
      -d "$(jq -nc --arg m "$m" '{model:$m,stream:true,max_tokens:512,messages:[{role:"user",content:"Reply with the single word OK."}]}')" 2>/dev/null)
    rc=$?
    echo "${line:-000 0 0} $rc" >> "$f.lat"
  done
  # Tool calling: the model must call read_file with a valid JSON argument (2 tries).
  for i in 1 2; do
    res=$(curl -sS --max-time "$max_time" "${auth[@]}" "$base/chat/completions" \
      -d "$(jq -nc --arg m "$m" '{model:$m,max_tokens:512,tool_choice:"auto",
            messages:[{role:"user",content:"Use the read_file tool to read /etc/hostname."}],
            tools:[{type:"function",function:{name:"read_file",description:"Read a file",
              parameters:{type:"object",properties:{path:{type:"string"}},required:["path"]}}}]}')" 2>/dev/null \
      | jq -r 'try (.choices[0].message.tool_calls[0].function | (.name=="read_file") and ((.arguments|fromjson|.path)|test("hostname"))) catch false' 2>/dev/null)
    [ "$res" = true ] && ok=$((ok+1))
  done
  awk -v m="$m" -v tool="$ok" '
    function srt(a, n,  i, j, t) { for (i=2;i<=n;i++) { t=a[i]; for (j=i-1; j>=1 && a[j]>t; j--) a[j+1]=a[j]; a[j+1]=t } }
    function pct(a, n, p,  i) { if (n==0) return -1; i=int(n*p); if (i<n*p) i++; if (i<1) i=1; return a[i] }
    { n++
      if ($1==200 && $4==0) { ok++; tt[ok]=$2; to[ok]=$3 }
      else { k = ($4==28) ? "timeout" : (($1!="000") ? "http" $1 : "err" $4); fl[k]++ } }
    END {
      srt(tt, ok); srt(to, ok)
      f=""; for (k in fl) f = f (f ? "," : "") k "x" fl[k]
      p50 = pct(to, ok, 0.5)
      printf "%d\t%s\t%d/%d\t%.1f\t%.1f\t%.1f\t%s\t%s/2\n", (ok ? p50 : 99999), m, ok, n, pct(tt, ok, 0.5), p50, (ok ? to[ok] : -1), (f ? f : "-"), tool
    }' "$f.lat" > "$f.res"
  echo "done: $m" >&2
}

for m in $models; do bench_one "$m" & done
wait

{
  printf 'model\tok/runs\tttfb_p50_s\ttotal_p50_s\ttotal_max_s\tfailures\ttoolcall\n'
  cat "$tmp"/*.res | sort -n | cut -f2-
} | awk -F'\t' '{ printf "%-36s %-8s %10s %11s %11s  %-16s %s\n", $1, $2, $3, $4, $5, $6, $7 }'
echo
echo "runs=$runs max_time=${max_time}s elapsed=${SECONDS}s  (sorted by median total time; models without a successful run last)"
echo "toolcall = valid read_file call out of 2. 'timeout' = no full answer within max_time."