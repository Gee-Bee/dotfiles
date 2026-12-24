# nixos/modules/ai/freellmapi/default.nix
{ config, lib, pkgs, primaryUser, ... }:

let
  port = 4000;
  backendPort = 4001;
  listenAddr = "127.0.0.1:${toString port}";
  backendAddr = "127.0.0.1:${toString backendPort}";
  stateDir = "/home/${primaryUser}/.local/state/freellmapi";
  providerKeysFile = "${config.repos.secrets.dir}/ai-keys.yaml";
  masterKeyFile = "${stateDir}/api-key";
  baseUrl = "http://${listenAddr}/v1";
  configJson = "${stateDir}/config.json";
  envFile = "${stateDir}/.env";
  adminPasswordFile = "${stateDir}/admin-password";

  composeFile = pkgs.writeText "freellmapi-compose.yml" ''
    services:
      freellmapi:
        image: ghcr.io/tashfeenahmed/freellmapi:latest
        container_name: freellmapi
        # In rootless Docker, container UID 0 maps to the host user; config.json is 0644 so the dropped node user can read it (state dir is 0700).
        user: "0:0"
        # Backend port is different from the socket-activated proxy port so ExecStartPost can poll it.
        ports:
          - "${backendAddr}:3001"
        env_file:
          - "${envFile}"
        environment:
          FREEAPI_CONFIG_PATH: "/run/freellmapi/config.json"
        volumes:
          - "freellmapi-data:/app/server/data"
          - "${configJson}:/run/freellmapi/config.json:ro"
        # systemd owns restarts; no pull policy so wakeups work offline.
        restart: "no"
    volumes:
      freellmapi-data:
        name: freellmapi-data
  '';

  genConfig = pkgs.writeShellApplication {
    name = "freellmapi-config";
    runtimeInputs = [ pkgs.coreutils pkgs.jq pkgs.yq-go ];
    text = builtins.readFile ./config.sh;
  };

  fetchApiKey = pkgs.writeShellApplication {
    name = "freellmapi-fetch-key";
    runtimeInputs = [ pkgs.coreutils pkgs.curl pkgs.jq ];
    text = builtins.readFile ./fetch-key.sh;
  };
in
{
  options.ai.gateway = lib.mkOption {
    type = lib.types.attrs;
    readOnly = true;
    default = { inherit baseUrl masterKeyFile; };
  };

  config = {
    /* Update image (flake update does not touch Docker images):
       docker pull ghcr.io/tashfeenahmed/freellmapi:latest
       systemctl --user restart freellmapi
    */
    # FREEAPI_CONFIG_PATH only inserts or updates keys by (platform, label); removed YAML keys must be deleted in the UI.
    systemd.user.services.freellmapi = {
      after = [ "docker.service" ];
      wants = [ "docker.service" ];
      unitConfig.StopWhenUnneeded = true;
      environment.DOCKER_HOST = "unix://%t/docker.sock";
      path = [ pkgs.docker pkgs.docker-compose ];
      serviceConfig = {
        ExecStartPre = "${lib.getExe genConfig} ${providerKeysFile} ${configJson} ${envFile} ${adminPasswordFile}";
        ExecStart = "${pkgs.docker-compose}/bin/docker-compose -p freellmapi -f ${composeFile} up --remove-orphans";
        ExecStartPost = "${lib.getExe fetchApiKey} http://${backendAddr} ${adminPasswordFile} ${masterKeyFile}";
        ExecStop = "${pkgs.docker-compose}/bin/docker-compose -p freellmapi -f ${composeFile} down";
        TimeoutStartSec = "3min";
        Restart = "on-failure";
        RestartSec = 5;
      };
    };

    # Socket activation: the first connection on the public port starts the gateway and its proxy.
    systemd.user.sockets.freellmapi-proxy = {
      wantedBy = [ "sockets.target" ];
      listenStreams = [ "${listenAddr}" ];
    };

    systemd.user.services.freellmapi-proxy = {
      # Stop the proxy if the backend crashes so the next request triggers a clean socket activation.
      bindsTo = [ "freellmapi.service" ];
      after = [ "freellmapi.service" ];
      serviceConfig.ExecStart =
        "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=30min ${backendAddr}";
    };
  };
}
