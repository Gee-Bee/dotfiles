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
        # In rootless Docker, container UID 0 maps to the host user for directory traversal; the entrypoint drops to UID 1000, so config.json is 0644 inside the 0700 stateDir.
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

  prepareScript = pkgs.writeShellApplication {
    name = "freellmapi-prepare";
    runtimeInputs = [ pkgs.coreutils pkgs.jq pkgs.yq-go ];
    text = builtins.readFile ./prepare.sh;
  };

  syncScript = pkgs.writeShellApplication {
    name = "freellmapi-sync";
    runtimeInputs = [ pkgs.coreutils pkgs.curl pkgs.jq ];
    text = builtins.readFile ./sync.sh;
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
    # sync.sh reconciles keys after start and deletes stale sync:* rows removed from ai-keys.yaml; manual and "disabled" rows stay untouched.
    systemd.user.services.freellmapi = {
      after = [ "docker.service" ];
      wants = [ "docker.service" ];
      unitConfig.StopWhenUnneeded = true;
      environment.DOCKER_HOST = "unix://%t/docker.sock";
      path = [ pkgs.docker pkgs.docker-compose ];
      serviceConfig = {
        ExecStartPre = "${lib.getExe prepareScript} ${providerKeysFile} ${configJson} ${envFile} ${adminPasswordFile}";
        ExecStart = "${pkgs.docker-compose}/bin/docker-compose -p freellmapi -f ${composeFile} up --remove-orphans";
        ExecStartPost = "${lib.getExe syncScript} http://${backendAddr} ${adminPasswordFile} ${masterKeyFile} ${configJson}";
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
