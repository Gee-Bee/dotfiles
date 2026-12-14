{ config, pkgs, ... }:

let
  inherit (config.repos) dotfiles secrets;

  bootstrap = pkgs.writeShellApplication {
    name = "bootstrap";
    runtimeInputs = with pkgs; [ bitwarden-cli jq git openssh gnumake coreutils ];
    text = ''
      umask 077
      trap 'bw lock >/dev/null 2>&1 || true' EXIT

      bw_server="https://vault.bitwarden.eu"
      if [ "$(bw config server 2>/dev/null || true)" != "$bw_server" ]; then
        bw config server "$bw_server"
      fi

      if bw login --check >/dev/null 2>&1; then
        BW_SESSION="$(bw unlock --raw)"
      else
        BW_SESSION="$(bw login --raw)"
      fi
      export BW_SESSION

      bw sync --session "$BW_SESSION" >/dev/null
      item="$(bw get item id_ed25519 --session "$BW_SESSION")"

      ssh_dir="$HOME/.ssh"
      priv="$ssh_dir/id_ed25519"
      pub="$ssh_dir/id_ed25519.pub"

      mkdir -p "$ssh_dir"
      chmod 700 "$ssh_dir"
      printf '%s' "$item" | jq -er '.sshKey.privateKey' > "$priv"
      chmod 600 "$priv"
      printf '%s' "$item" | jq -er '.sshKey.publicKey' > "$pub"
      chmod 644 "$pub"

      secrets_repo="$(printf '%s' "$item" | jq -er '.notes | gsub("^\\s+|\\s+$"; "")')"
      if [ -z "$secrets_repo" ]; then
        printf 'Missing secrets repository URL in id_ed25519 notes\n' >&2
        exit 1
      fi

      # First-time bootstrap needs to use the newly written key and accept GitHub's host key.
      export GIT_SSH_COMMAND="ssh -i $priv -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"

      if [ -e "${dotfiles.dir}/.git" ]; then
        git -C "${dotfiles.dir}" remote set-url origin "${dotfiles.url}"
      else
        mkdir -p "$(dirname "${dotfiles.dir}")"
        git clone "${dotfiles.url}" "${dotfiles.dir}"
      fi

      if [ ! -e "${secrets.dir}/.git" ]; then
        mkdir -p "$(dirname "${secrets.dir}")"
        git clone "$secrets_repo" "${secrets.dir}"
      fi

      make -C "${secrets.dir}" links
    '';
  };
in
{
  environment.systemPackages = [ bootstrap ];
}
