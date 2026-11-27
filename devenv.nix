# Tools for this repo: OpenTofu (proxmox/tofu, truenas/tofu), Ansible (ansible/), and the NixOS VM tooling.
# The Vault password is entered interactively (--ask-vault-pass); nothing secret lives here.
{ pkgs, config, ... }:

let
  collections = "${config.devenv.state}/ansible/collections";
in
{
  packages = [
    pkgs.opentofu
    # NixOS containers VM: secrets (sops-nix + age), install, public-repo secret scan.
    pkgs.sops
    pkgs.age
    pkgs.ssh-to-age
    pkgs.nixos-anywhere
    pkgs.gitleaks
    # Proxmox reinstall: unattended-installer ISO (proxmox/install), root password hash.
    pkgs.proxmox-auto-install-assistant
    pkgs.mkpasswd
  ];

  # Ansible from PyPI in a project venv (.devenv/state/venv): nixpkgs lags behind
  # (2.21 / 25.8 when this was written). Bump the pins to update; devenv reinstalls.
  languages.python = {
    enable = true;
    venv.enable = true;
    venv.requirements = ''
      ansible-core==2.22.0
      ansible-lint==26.11.0
    '';
  };

  # Collections pinned in ansible/requirements.yml are installed into the project
  # (not ~/.ansible) when missing or when the pin changes, after the venv is ready.
  env.ANSIBLE_COLLECTIONS_PATH = collections;
  tasks."homelab:ansible-collections" = {
    exec = ''
      ${config.devenv.state}/venv/bin/ansible-galaxy collection install --force \
        -r ansible/requirements.yml -p ${collections} >/dev/null
      cp ansible/requirements.yml ${collections}/.requirements.yml
    '';
    # Skip when the installed pin matches and the collections are present.
    status = ''
      cmp -s ansible/requirements.yml ${collections}/.requirements.yml \
        && [ -n "$(ls -A ${collections}/ansible_collections 2>/dev/null)" ]
    '';
    after = [ "devenv:python:virtualenv" ];
    before = [ "devenv:enterShell" ];
  };
}
