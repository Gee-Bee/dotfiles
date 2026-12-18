# nixos/modules/ai/litellm.nix
{ config, lib, pkgs, ... }:

let
  # Model lists, best first. Numbers: ai-bench 2026-12-17, 5 runs per model, median total latency,
  # successful runs, valid tool calls. Quality is NOT measured by ai-bench.
  #
  # How to update the lists:
  #   1. List what each provider serves now (commands at the bottom of this comment) and add candidates.
  #   2. Run `nix-up`, then `sudo systemctl stop litellm` so models.yaml is regenerated.
  #   3. Run `bash ~/src/dotfiles/nixos/modules/ai/scripts/ai-bench.sh | wl-copy`: it benchmarks every served model
  #      (latency, timeouts, tool calling) and prints a table sorted by median latency.
  #   4. Reorder the lists best-first, drop models with timeouts or failed tool calls, refresh the numbers below
  #      and pick the default model in opencode.nix. Check code quality of the top candidates on a real task.
  #
  # Provider model lists (paste directly into fish):
  #   Gemini:
  #      set -l k (nix run nixpkgs#yq-go -- -r '.gemini_keys[0]' ~/src/.dotfiles/litellm-keys.yaml)
  #      set -l u (string join "" "https:" "//" "generativelanguage." "googleapis.com" "/v1beta/models")
  #      curl -sS -H "x-goog-api-key: $k" "$u" | jq -r '.models[] | select(.supportedGenerationMethods[]? == "generateContent") | .name | sub("^models/"; "")' | sort | wl-copy
  #   NIM:
  #      set -l k (nix run nixpkgs#yq-go -- -r '.nvidia_keys[0]' ~/src/.dotfiles/litellm-keys.yaml)
  #      set -l u (string join "" "https:" "//" "integrate." "api." "nvidia.com" "/v1/models")
  #      curl -sS -H "Authorization: Bearer $k" "$u" | jq -r '.data[].id' | sort | wl-copy
  #
  # Direct 1:1 model names so OpenCode displays the exact upstream model without hidden cross-family fallbacks.
  geminiModels = [
    "gemini-3.5-flash-lite" # 0.7 s, 5/5, tools 2/2: fastest and reliable, but weak answers in manual use; explore/helpers only
    "gemini-4-hydrogen" # 2.4 s but 2/5 timeouts, tools 1/2; Google caps it at 5 RPM, 20 RPD and 250k input tokens/min per key; hit the input-token cap and could not finish the docs research task
    "gemini-3.6-flash" # 29 s per call, 5/5, tools 2/2: reliable but slow
    "gemini-3.5-flash" # 30 s, 2/5 timeouts, tools 1/2: worse than 3.6 on every measure, candidate to drop
  ];

  # Verified live on NVIDIA NIM free tier (HTTP 200 + 2-turn tool_calls); bolt-e4b excluded (HTTP 400).
  nimModels = [
    "nvidia/nemotron-3.5-super-vl-120b-a12b" # 1.6 s, 5/5, tools 2/2; 3.1 min per quality-benchmark task (qwen: 10.2 min); missed the compaction answer on the docs research task
    "nvidia/nemotron-3.5-lightning-30b-a3b" # 1.8 s, 5/5, tools 2/2
    "qwen/qwen4-35b-a3b" # 1.2 s, 5/5, tools 2/2; best answers on the docs research task (4/4), rated weak in earlier manual use, ~60k reasoning tokens per benchmark task
  ];

  nimBase = "https://" + "integrate." + "api." + "nvidia.com" + "/v1";
  baseUrl = "http://" + "127.0.0.1" + ":${toString port}" + "/v1";

  geminiDeploymentParams = {
    # Override httpx's 600s default so a stalled GCP project fails over within 60s instead of hanging for 6m
    # (ai-bench saw hangs up to 90s+). gemini-3.6-flash steps with long reasoning can exceed 60s and will time out.
    timeout = 60;
    # Google omits Retry-After on daily 429s; 300s stops LiteLLM from re-probing exhausted keys every 5s.
    cooldown_time = 300;
  };

  masterKeyFile = "${config.repos.secrets.dir}/litellm-master-key";
  providerKeysFile = "${config.repos.secrets.dir}/litellm-keys.yaml";

  port = 4000;
  backendPort = 4001;
in
{
  options.ai.gateway = lib.mkOption {
    type = lib.types.attrs;
    readOnly = true;
    default = { inherit geminiModels nimModels masterKeyFile baseUrl; };
  };

  config = {
    services.litellm = {
      enable = true;
      host = "127.0.0.1";
      port = backendPort;
      settings = {
        include = [ "/run/litellm/models.yaml" ];
        # Strip unsupported fields (e.g. reasoning_effort) when calling endpoints that reject them.
        litellm_settings.drop_params = true;
      };
    };

    systemd.services.litellm = {
      wantedBy = lib.mkForce [ ];
      unitConfig.StopWhenUnneeded = true;
      serviceConfig = {
        # DynamicUser + ProtectHome blocks direct $HOME reads; pass secrets via systemd credentials.
        LoadCredential = [
          "master-key:${masterKeyFile}"
          "keys.yaml:${providerKeysFile}"
        ];
        # Python startup exceeds systemd's 10s default before proxy forwarding begins.
        TimeoutStartSec = "2min";
        ExecStartPost =
          "${pkgs.curl}/bin/curl -s -o /dev/null --retry-connrefused --retry 120 --retry-delay 1 "
          + "http://" + "127.0.0.1" + ":${toString backendPort}" + "/health/liveliness";
      };
      # Expand per-provider API keys from LoadCredential into /run/litellm/models.yaml at runtime so
      # secrets never enter the world-readable /nix/store, DynamicUser can read them, and adding keys
      # to litellm-keys.yaml only requires `sudo systemctl stop litellm` (which also recalculates
      # RateLimitErrorRetries to `gemini_keys - 1` without a NixOS rebuild).
      preStart = ''
        ${pkgs.yq-go}/bin/yq -o=json '.' "$CREDENTIALS_DIRECTORY/keys.yaml" \
          | ${pkgs.jq}/bin/jq \
              --rawfile master "$CREDENTIALS_DIRECTORY/master-key" \
              --argjson gemini '${builtins.toJSON geminiModels}' \
              --argjson nim '${builtins.toJSON nimModels}' \
              --argjson geminiParams '${builtins.toJSON geminiDeploymentParams}' \
              --arg nimBase '${nimBase}' '
            ([((.gemini_keys | length) - 1), 0] | max) as $retries |
            {
              general_settings: { master_key: ($master | rtrimstr("\n")) },
              # Default routing_strategy (simple-shuffle) and unset allowed_fails ensure even distribution
              # across all GCP projects and immediate cooldown on the first 429 (verified in litellm 1.108.0).
              router_settings: {
                model_group_retry_policy: (
                  $gemini | map({
                    key: .,
                    value: {
                      # Sweep all remaining GCP project keys when one hits its 20 RPD free-tier quota.
                      RateLimitErrorRetries: $retries,
                      # Cap slow 60s timeout retries at 1 so a model-wide hang fails in <=120s instead of 480s.
                      TimeoutErrorRetries: 1,
                      # Cap transient 503 retries at 1 because LiteLLM retries immediately (sleep=0) on healthy keys.
                      ServiceUnavailableErrorRetries: 1
                    }
                  }) | from_entries
                )
              },
              model_list: (
                [ .gemini_keys[] as $k | $gemini[] as $m
                  | { model_name: $m, litellm_params: ($geminiParams + { model: ("gemini/" + $m), api_key: $k }) } ]
                + [ (.nvidia_keys // [])[] as $k | $nim[] as $m
                  | { model_name: $m, litellm_params: { model: ("openai/" + $m), api_key: $k, api_base: $nimBase } } ]
              )
            }' > "$RUNTIME_DIRECTORY/models.yaml"
      '';
    };

    systemd.sockets.litellm-proxy = {
      wantedBy = [ "sockets.target" ];
      listenStreams = [ "127.0.0.1:${toString port}" ];
    };

    systemd.services.litellm-proxy = {
      # Stop the proxy if the backend crashes so the next request triggers a clean socket activation.
      bindsTo = [ "litellm.service" ];
      after = [ "litellm.service" ];
      serviceConfig.ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=30min 127.0.0.1:${toString backendPort}";
    };
  };
}