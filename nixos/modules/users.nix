# Service account matching the TrueNAS Mapall user, plus an SSH-key-only admin.
_:

let
  adminKeys = [
    # Laptop key (also published at github.com/LCernei.keys).
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILLiuwJMXXgIzkye+AxzUQyvhHhyW++QsAU8eMwrmsge"
    # JCernei (published at github.com/JCernei.keys).
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMwrcng5yf5Oy0oNoUrWRqnnX/CjOwYWHYlYcUG6H2+N"
  ];
in
{
  users = {
    mutableUsers = false;

    # Owns /srv/appdata/<app>; containers run as 1000:1000. Matches TrueNAS `homelab` (Mapall).
    groups.homelab.gid = 1000;
    users = {
      homelab = {
        isSystemUser = true;
        uid = 1000;
        group = "homelab";
        description = "Container app data owner (TrueNAS Mapall)";
      };

      lc = {
        isNormalUser = true;
        uid = 1001;
        extraGroups = [
          "wheel"
          "docker"
        ];
        openssh.authorizedKeys.keys = adminKeys;
      };

      root.openssh.authorizedKeys.keys = adminKeys;
    };
  };

  # No passwords exist on this host, so sudo cannot ask for one.
  security.sudo.wheelNeedsPassword = false;
}
