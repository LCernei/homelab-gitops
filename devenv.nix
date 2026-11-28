# Tools for this repo: OpenTofu (proxmox/tofu, truenas/tofu) and the NixOS VM tooling.
# Nothing secret lives here.
{ pkgs, ... }:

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

}
