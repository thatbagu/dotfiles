# The homelab's nixlab settings (see nixlab's docs/configuration.md). The nodes
# and the Kubernetes render are built from this with nixlab.lib.mkNixlab in
# flake.nix; the homelab's own apps (cv, cv-tui) are in apps/, the nodes'
# hardware and extras in hosts/.
{
  username = "egor";
  timezone = "Asia/Almaty";
  clusterSshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOQRS6OzC9Ip5lUhIyFvG03KgyupxJE55gmY3Dis0u18 cluster";

  nodes = {
    meowth = {
      hostname = "meowth";
      master = true;
      disk = "/dev/disk/by-id/ata-FORESEE_512GB_SSD_PEJ242Q029829";
      encrypt = true;
      tags = [
        "homelab"
        "master"
        "meowth"
      ];
    };
    psyduck = {
      hostname = "psyduck";
      master = false;
      disk = "/dev/disk/by-id/ata-FORESEE_512GB_SSD_PEJ242Q033811";
      encrypt = true;
      tags = [
        "homelab"
        "worker"
        "psyduck"
      ];
    };
    bulbasaur = {
      hostname = "bulbasaur";
      master = false;
      disk = "/dev/disk/by-id/ata-FORESEE_512GB_SSD_PEJ242Q047291";
      encrypt = true;
      tags = [
        "homelab"
        "worker"
        "bulbasaur"
      ];
    };
  };

  domain = "egor.house";
  cloudflare = {
    enable = true;
    # The CV site, behind Cloudflare's proxy; ssh.mlship.dev (DNS-only) is
    # for its SSH terminal on :2001, which the proxy wouldn't pass.
    ddns.records = [
      {
        name = "mlship.dev";
        proxied = true;
      }
      {
        name = "ssh.mlship.dev";
        zone = "mlship.dev";
      }
    ];
  };

  # Nextcloud from the App Catalog (v0.34.0): VPN-only, with "Log in with
  # VPN" through single sign-on.
  apps.nextcloud = {
    enable = true;
    # On k3s as a NixOS image (systemd in the pod), as it ran before v0.35.0;
    # the nodes build the image when they switch.
    nixosImage = true;
  };
  # The Signal and Telegram proxies: catalog apps since v0.33.0.
  apps.signal-proxy.enable = true;
  apps.telegram-proxy.enable = true;
  # Single sign-on (Dex at auth.egor.house, VPN users only): VPN users are
  # signed in by their VPN address, as wireguardUsers.<name>.ssoUser.
  sso.enable = true;

  # HAProxy in front of nginx: shares :443 with the Telegram proxy, serves
  # mlship.dev, and forwards SSH to the CV's terminal UI. The ISP blocks
  # inbound :22, so the public one is `ssh -p 2001 ssh.mlship.dev` (router
  # :2001 -> here).
  edge = {
    # Explicit: it was on only because the Telegram proxy turns it on, so
    # turning that off would have dropped mlship.dev and the SSH TUI.
    enable = true;
    domains = [ "mlship.dev" ];
    tcp."22" = "cv-tui.cv.svc.cluster.local:2222";
    tcp."2001" = "cv-tui.cv.svc.cluster.local:2222";
  };

  k3s = {
    # meowth's SSD stalls for seconds on cache flushes; longer leader
    # election keeps them from restarting the control plane.
    leaderElection = {
      leaseDuration = "60s";
      renewDeadline = "40s";
    };
    # Workers rejoin after a reinstall (their node password is the k3s token).
    stableNodePasswords = true;
  };

  # Argo CD syncs the rendered manifests from this repo's k8s-rendered branch.
  gitRepository = "https://github.com/thatbagu/dotfiles.git";
  renderedBranch = "k8s-rendered";

  # Every night the nodes build their configuration from main and switch,
  # one at a time: meowth 03:30, then the workers 15 minutes apart. A node
  # reboots only when its kernel changed, and only between 03:00 and 06:00.
  # main itself is updated weekly (.github/workflows/update.yml).
  autoUpgrade.enable = true;

  # Nightly Longhorn backups of every volume to Cloudflare R2, keeping 14. Keys: SOPS
  # backup_s3_access_key_id / backup_s3_secret_access_key.
  backups = {
    enable = true;
    target = "s3://homelab-backup@auto/longhorn"; # R2's region is "auto"
    s3Endpoint = "https://ac82cafee9c2ed14c3bd48416f96d262.r2.cloudflarestorage.com";
    # Per-app backups (VolSync + restic) to the same bucket, restorable one
    # app at a time with nixlab-restore. Key: SOPS backup_restic_password.
    apps.enable = true;
  };

  # Prometheus + alerts, pushed to the phone over ntfy (SOPS
  # monitoring_ntfy_url, grafana_admin_password).
  monitoring = {
    enable = true;
    alerts.ntfy.enable = true;
  };

  metallbPool = "192.168.1.192/26";
  piholeIp = "192.168.1.250";
  wireguardIp = "192.168.1.194";
  nginxIp = "192.168.1.193";
  upstreamDns = "192.168.1.1";
  # The cluster ports (API, kubelet, VXLAN, NodePorts) answer only the LAN.
  lan = {
    subnet = "192.168.1.0/24";
    restrictClusterPorts = true;
  };

  vpn = {
    subnet = "10.0.100.0/24";
    # Kept as before: family (Anya) reaches only home services through the
    # VPN proxy; friends and guests get a few LAN hosts.
    groups = {
      family.allowedNetworks = [ ];
      friends.allowedNetworks = [ "192.168.1.100/28" ];
      guests.allowedNetworks = [ "192.168.1.110/30" ];
    };
  };

  wireguardUsers = {
    "egor-main" = {
      ip = "10.0.100.2";
      ssoUser = "egor";
      group = "admin";
      publicKeySecret = "egor_main_wg_public_key";
      allowedIPs = "0.0.0.0/0";
      description = "Egor's main machine - full admin access";
      enabled = true;
    };
    "anya-phone" = {
      ip = "10.0.100.11";
      ssoUser = "anya";
      group = "family";
      publicKeySecret = "anya_phone_wg_public_key";
      allowedIPs = "10.0.100.0/24, 192.168.1.250/32";
      description = "Anya's phone - home services, Nextcloud auto-login";
      enabled = true;
    };
    "anya-laptop" = {
      ip = "10.0.100.12";
      ssoUser = "anya";
      group = "family";
      publicKeySecret = "anya_laptop_wg_public_key";
      allowedIPs = "10.0.100.0/24, 192.168.1.250/32";
      description = "Anya's laptop - home services, Nextcloud auto-login";
      enabled = true;
    };
    "friend-test" = {
      ip = "10.0.100.20";
      group = "friends";
      publicKeySecret = "dsh_wg_public_key";
      # Pi-hole (192.168.1.250) too: the client's DNS server, unreachable
      # without it (no name resolution while connected).
      allowedIPs = "192.168.1.100/28, 192.168.1.250/32";
      description = "friend access to limited services";
      enabled = true;
    };
  };
}
