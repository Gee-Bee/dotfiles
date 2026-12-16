{ config, lib, pkgs, ... }:

let
  # Role aliases exposed to OpenCode; all fallback transitions stay inside LiteLLM.
  aliases = {
    plan = "gemini-plan"; # Deep reasoning; low call count fits 20 RPD per GCP project.
    build = "gemini-build"; # Primary coding alias backed by verified free-tier Gemini Flash models.
    buildBackup = "gemini-build-backup"; # Second free-tier Gemini Flash generation (separate 20 RPD/project pool).
    helper = "gemini-helper"; # Separate PerProjectPerModel pool for explore, titles, and summaries.
    nimBuild = "nim-build"; # Free NIM coding fallback once daily Gemini Flash quotas are exhausted.
    nimBuildBackup = "nim-build-backup"; # Secondary verified 2-turn tool model inside NIM.
    nimHelper = "nim-helper"; # Fast NIM backup (~0.9-1.3s/turn) for helper tasks.
  };

  # How to refresh models (every few months; paste directly into fish):
  #   1. List live Gemini models:
  #      set -l k (nix run nixpkgs#yq-go -- -r '.gemini_keys[0]' ~/src/.dotfiles/litellm-keys.yaml)
  #      set -l u (string join "" "https:" "//" "generativelanguage." "googleapis.com" "/v1beta/models")
  #      curl -sS -H "x-goog-api-key: $k" "$u" | jq -r '.models[] | select(.supportedGenerationMethods[]? == "generateContent") | .name | sub("^models/"; "")' | sort
  #   2. List live NIM models:
  #      set -l k (nix run nixpkgs#yq-go -- -r '.nvidia_keys[0]' ~/src/.dotfiles/litellm-keys.yaml)
  #      set -l u (string join "" "https:" "//" "integrate." "api." "nvidia.com" "/v1/models")
  #      curl -sS -H "Authorization: Bearer $k" "$u" | jq -r '.data[].id' | sort
  #   3. Edit upstream IDs in geminiModels/nimModels below, run `nix-up`, then verify all deployments via:
  #      set -l mk (cat ~/src/.dotfiles/litellm-master-key)
  #      set -l u (string join "" "http:" "//" "127.0.0.1" ":4000" "/health")
  #      curl -sS -H "Authorization: Bearer $mk" "$u" | jq '{healthy: ([.healthy_endpoints[].model] | unique), unhealthy: ([.unhealthy_endpoints[] | {model, error}] | unique)}'
  #   4. To add API keys only, edit ~/src/.dotfiles/litellm-keys.yaml and run `sudo systemctl stop litellm` (no rebuild).
  geminiModels = {
    ${aliases.plan} = "gemini/gemini-4-hydrogen";
    ${aliases.build} = "gemini/gemini-3.6-flash";
    ${aliases.buildBackup} = "gemini/gemini-3.5-flash";
    ${aliases.helper} = "gemini/gemini-3.5-flash-lite";
  };

  # Verified live on NVIDIA NIM free tier (HTTP 200 + 2-turn tool_calls); exclude bolt-e4b (HTTP 400).
  nimModels = {
    ${aliases.nimBuild} = "openai/qwen/qwen4-35b-a3b";
    ${aliases.nimBuildBackup} = "openai/nvidia/nemotron-3.5-super-vl-120b-a12b";
    ${aliases.nimHelper} = "openai/nvidia/nemotron-3.5-lightning-30b-a3b";
  };

  # Join URL parts with "+" so subdomains and versioned paths stay intact.
  nimBase = "https://" + "integrate." + "api." + "nvidia.com" + "/v1";
  baseUrl = "http://" + "127.0.0.1" + ":${toString port}" + "/v1";

  # Lowest-level per-deployment overrides injected into litellm_params (verified in litellm 1.108.0).
  geminiDeploymentParams = {
    # Allow up to 180s for long reasoning turns without cutting off valid Gemini responses.
    timeout = 180;
    # Google omits Retry-After on daily 429s; 300s avoids re-probing exhausted GCP projects every few seconds.
    cooldown_time = 300;
  };
  nimDeploymentParams = {
    # Fail fast if a busy NIM endpoint stalls before sending the first SSE chunk.
    stream_timeout = 25;
    # Keep full request timeout high enough for multi-thousand-token reasoning streams once chunks flow.
    timeout = 180;
    # Re-admit transiently throttled NIM keys quickly after short busy spikes.
    cooldown_time = 5;
  };

  # Separate retry budgets per provider family (dict[str, RetryPolicy] verified in litellm 1.108.0).
  geminiRetryPolicy = {
    # 7 retries sweep the remaining 7 of 8 GCP project keys on 429; cap slow timeout/503 retries at 1.
    RateLimitErrorRetries = 7;
    TimeoutErrorRetries = 1;
    ServiceUnavailableErrorRetries = 1;
  };
  nimRetryPolicy = {
    # Retry short NIM 429/503 busy spikes aggressively before failing over to the next NIM model.
    RateLimitErrorRetries = 10;
    TimeoutErrorRetries = 2;
    ServiceUnavailableErrorRetries = 6;
  };

  masterKeyFile = "${config.repos.secrets.dir}/litellm-master-key";
  providerKeysFile = "${config.repos.secrets.dir}/litellm-keys.yaml";

  port = 4000; # Client-facing socket proxy port.
  backendPort = 4001; # On-demand LiteLLM backend port.
in
{
  options.ai.gateway = lib.mkOption {
    type = lib.types.attrs;
    readOnly = true;
    description = "Gateway values shared with the OpenCode config.";
    default = {
      inherit aliases geminiModels nimModels masterKeyFile baseUrl;
    };
  };

  config = {
    # Reload added keys with `sudo systemctl stop litellm` (no rebuild); next call starts it.
    # Each Gemini key must belong to a separate GCP project because quotas are project-scoped.
    services.litellm = {
      enable = true;
      host = "127.0.0.1";
      port = backendPort;
      settings = {
        # Generated by preStart inside RuntimeDirectory (/run/litellm).
        include = [ "/run/litellm/models.yaml" ];
        litellm_settings = {
          # Strip backend-only fields when failing over across providers.
          drop_params = true;
        };
        router_settings = {
          # Track per-key latency in memory (reset on 30m idle exit) to steer traffic to healthy keys.
          routing_strategy = "latency-based-routing";
          # Small catch-all budget because 429, timeout, and 503 use model_group_retry_policy below.
          num_retries = 2;
          # Conservative default for any group omitted from model_group_retry_policy.
          retry_policy = geminiRetryPolicy;
          # Scope retry counts to 8 GCP project keys on Gemini and transient busy spikes on NIM.
          model_group_retry_policy =
            (lib.mapAttrs (_: _: geminiRetryPolicy) geminiModels)
            // (lib.mapAttrs (_: _: nimRetryPolicy) nimModels);
          # Cool down a key after its first failure so retries rotate across all 8 GCP keys.
          allowed_fails = 1;
          # Isolate aliases.plan to preserve Gemini thought signatures; cascade build across free pools.
          fallbacks = [
            { ${aliases.build} = [ aliases.buildBackup aliases.nimBuild aliases.nimBuildBackup ]; }
            { ${aliases.helper} = [ aliases.nimHelper ]; }
          ];
        };
      };
    };

    # Start on first socket connection and exit after 30m idle to free RAM between sessions.
    systemd.services.litellm = {
      wantedBy = lib.mkForce [ ];
      unitConfig.StopWhenUnneeded = true;

      serviceConfig = {
        # Read secrets as root because DynamicUser + ProtectHome denies direct access to $HOME.
        LoadCredential = [
          "master-key:${masterKeyFile}"
          "keys.yaml:${providerKeysFile}"
        ];
        # 2min overrides systemd's 10s default so Python imports finish before proxy forwarding.
        TimeoutStartSec = "2min";
        # 30s lets uvicorn exit gracefully instead of hitting systemd's 10s SIGKILL default.
        TimeoutStopSec = "30s";
        ExecStartPost =
          "${pkgs.curl}/bin/curl -s -o /dev/null --retry-connrefused --retry 120 --retry-delay 1 "
          + "http://" + "127.0.0.1" + ":${toString backendPort}" + "/health/liveliness";
      };

      # Expand every provider key across every alias with provider-specific deployment overrides.
      preStart = ''
        ${pkgs.yq-go}/bin/yq -o=json '.' "$CREDENTIALS_DIRECTORY/keys.yaml" \
          | ${pkgs.jq}/bin/jq \
              --rawfile master "$CREDENTIALS_DIRECTORY/master-key" \
              --argjson gemini '${builtins.toJSON geminiModels}' \
              --argjson nim '${builtins.toJSON nimModels}' \
              --argjson geminiParams '${builtins.toJSON geminiDeploymentParams}' \
              --argjson nimParams '${builtins.toJSON nimDeploymentParams}' \
              --arg nimBase '${nimBase}' '{
            # Empty list marks connections as direct (no reverse proxy), silencing login_throttle warnings.
            general_settings: { master_key: ($master | rtrimstr("\n")), trusted_proxy_ranges: [] },
            model_list: (
              [ .gemini_keys[] as $k | $gemini | to_entries[]
                | { model_name: .key, litellm_params: ($geminiParams + { model: .value, api_key: $k }) } ]
              + [ (.nvidia_keys // [])[] as $k | $nim | to_entries[]
                | { model_name: .key, litellm_params: ($nimParams + { model: .value, api_key: $k, api_base: $nimBase }) } ]
            )
          }' > "$RUNTIME_DIRECTORY/models.yaml"
      '';
    };

    systemd.sockets.litellm-proxy = {
      wantedBy = [ "sockets.target" ];
      listenStreams = [ "127.0.0.1:${toString port}" ];
    };

    systemd.services.litellm-proxy = {
      # Use bindsTo (not requires) so a backend crash also stops the proxy for clean socket restart.
      bindsTo = [ "litellm.service" ];
      after = [ "litellm.service" ];
      serviceConfig.ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=30min 127.0.0.1:${toString backendPort}";
    };
  };
}
