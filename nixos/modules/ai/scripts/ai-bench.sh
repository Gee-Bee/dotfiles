#!/usr/bin/env bash
# ai-bench: speed + basic tool-call check for every model the LiteLLM gateway serves.
# Usage: bash ai-bench.sh [runs=5] [max_time_s=90] [model_regex]     e.g.  bash ai-bench.sh 2 90 '@cf/|:free' | wl-copy
# Models are read from /v1/models, so new or removed models need no edits here.
# Cost: (runs + 3) requests per model; keys are never printed; progress goes to stderr.
set -u
runs=${1:-5}
max_time=${2:-90}
model_filter=${3:-}
key_file=${AI_BENCH_KEY_FILE:-$HOME/src/.dotfiles/litellm-master-key}
base=${AI_BENCH_URL:-http://127.0.0.1:4000/v1}
mk=$(cat "$key_file") || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

auth=(-H "Authorization: Bearer $mk" -H 'Content-Type: application/json')
tools='[{"type":"function","function":{"name":"read_file","description":"Read a file","parameters":{"type":"object","properties":{"path":{"type":"string"}},"required":["path"]}}}]'
check_tool='try (.choices[0].message.tool_calls[0].function | (.name=="read_file") and ((.arguments|fromjson|.path)|test("hostname"))) catch false'

# The first call also wakes the socket-activated gateway (cold start takes ~20 s).
echo "listing models (wakes the gateway)..." >&2
models=$(curl -sS --max-time 150 -H "Authorization: Bearer $mk" "$base/models" | jq -r '.data[] | select(.available != false) | .id' | sort) || exit 1
[ -n "$models" ] || { echo "no models returned by $base/models" >&2; exit 1; }
if [ -n "$model_filter" ]; then
  models=$(printf '%s\n' "$models" | grep -E "$model_filter") || { echo "no models match $model_filter" >&2; exit 1; }
fi

bench_one() {
  local m=$1 f="$tmp/${1//\//_}" i line rc ok=0 twoturn=0 res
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
      -d "$(jq -nc --arg m "$m" --argjson tools "$tools" '{model:$m,max_tokens:512,tool_choice:"auto",
            messages:[{role:"user",content:"Use the read_file tool to read /etc/hostname."}],
            tools:$tools}')" 2>/dev/null \
      | jq -r "$check_tool" 2>/dev/null)
    [ "$res" = true ] && ok=$((ok+1))
  done
  # Two-turn tool calling: history has an assistant tool_calls message with content null.
  res=$(curl -sS --max-time "$max_time" "${auth[@]}" "$base/chat/completions" \
    -d "$(jq -nc --arg m "$m" --argjson tools "$tools" '{model:$m,max_tokens:512,tool_choice:"auto",tools:$tools,
          messages:[
            {role:"user",content:"Use the read_file tool to read /etc/hostname."},
            {role:"assistant",content:null,tool_calls:[{id:"call_1",type:"function",function:{name:"read_file",arguments:"{\"path\":\"/etc/hostname\"}"}}]},
            {role:"tool",tool_call_id:"call_1",content:"t530"},
            {role:"user",content:"Use the read_file tool to read /etc/hostname again."}
          ]}')" 2>/dev/null \
    | jq -r "$check_tool" 2>/dev/null)
  [ "$res" = true ] && twoturn=1
  awk -v m="$m" -v tool="$ok" -v twoturn="$twoturn" '
    function srt(a, n,  i, j, t) { for (i=2;i<=n;i++) { t=a[i]; for (j=i-1; j>=1 && a[j]>t; j--) a[j+1]=a[j]; a[j+1]=t } }
    function pct(a, n, p,  i) { if (n==0) return -1; i=int(n*p); if (i<n*p) i++; if (i<1) i=1; return a[i] }
    { n++
      if ($1==200 && $4==0) { ok++; tt[ok]=$2; to[ok]=$3 }
      else { k = ($4==28) ? "timeout" : (($1!="000") ? "http" $1 : "err" $4); fl[k]++ } }
    END {
      srt(tt, ok); srt(to, ok)
      f=""; for (k in fl) f = f (f ? "," : "") k "x" fl[k]
      p50 = pct(to, ok, 0.5)
      printf "%d\t%s\t%d/%d\t%.1f\t%.1f\t%.1f\t%s\t%s/2\t%d/1\n", (ok ? p50 : 99999), m, ok, n, pct(tt, ok, 0.5), p50, (ok ? to[ok] : -1), (f ? f : "-"), tool, twoturn
    }' "$f.lat" > "$f.res"
  echo "done: $m" >&2
}

for m in $models; do bench_one "$m" & done
wait

{
  printf 'model\tok/runs\tttfb_p50_s\ttotal_p50_s\ttotal_max_s\tfailures\ttoolcall\ttwoturn\n'
  cat "$tmp"/*.res | sort -n | cut -f2-
} | awk -F'\t' '{ printf "%-46s %-8s %10s %11s %11s  %-16s %-8s %s\n", $1, $2, $3, $4, $5, $6, $7, $8 }'
echo
echo "runs=$runs max_time=${max_time}s elapsed=${SECONDS}s  (sorted by median total time; models without a successful run last)"
echo "toolcall = valid read_file call out of 2. twoturn = valid second tool call with assistant content null history (0/1). 'timeout' = no full answer within max_time."