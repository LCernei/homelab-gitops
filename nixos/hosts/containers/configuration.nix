# Containers VM (Proxmox VM 200): Docker host for the Komodo-managed app stacks.
# Deploy: nixos-rebuild switch --flake .#containers --target-host root@<containers-address>
{ pkgs, ... }:

{
  imports = [
    ./hardware.nix
    ./disko.nix
    ../../modules/users.nix
    ../../modules/appdata.nix
    ../../modules/nas-mounts.nix
    ../../modules/docker.nix
    ../../modules/secrets.nix
    ../../modules/komodo.nix
    ../../modules/backups.nix
  ];

  networking = {
    hostName = "containers";
    # DHCP on the single virtio NIC; the address is reserved by MAC on the router.
    useNetworkd = true;
    useDHCP = true;
    # Docker adds its own rules for published Compose ports; the firewall guards host
    # services (SSH only).
    firewall.enable = true;
  };
  systemd.network.enable = true;

  homelab.backups.enable = true;

  # Ghostty's terminfo, so pagers and TUIs work over SSH from the Ghostty terminal.
  environment.systemPackages = [ pkgs.ghostty.terminfo ];

  time.timeZone = "Europe/Chisinau";
  i18n.defaultLocale = "en_US.UTF-8";

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      # Root over SSH (keys only) for `nixos-rebuild --target-host` deploys.
      PermitRootLogin = "prohibit-password";
    };
  };

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [ "root" ];
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  # No unattended upgrades: changes arrive through flake.lock bumps and an explicit deploy.
  system.autoUpgrade.enable = false;

  # First installed release; never change it after install.
  system.stateVersion = "26.05";
}
