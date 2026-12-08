# Extras for the homelab nodes, on top of nixlab's (extraNixosModules in
# flake.nix): the shell setup. Takes this flake's inputs: the `inputs` nixlab
# passes to modules are its own.
inputs:
{ lib, pkgs, username, hostname, ... }:

{
  imports = [
    inputs.stylix.nixosModules.stylix
    inputs.home-manager.nixosModules.home-manager
  ];

  # Shell setup: fish, nixvim, zellij, k9s, …
  programs.fish.enable = true;
  users.users.${username}.shell = pkgs.fish;
  home-manager = {
    useUserPackages = true;
    useGlobalPkgs = true;
    backupFileExtension = "-backup";
    extraSpecialArgs = {
      inherit inputs;
      claude-code = inputs.claude-code.packages.x86_64-linux.default;
    };
    users.${username} = {
      imports = [
        (./. + "/${hostname}/user.nix")
        inputs.nixvim.homeModules.nixvim
      ];
      # copilot.lua v2.0.2 (nixvim): GitHub's tarball of the tag no longer has
      # nixpkgs' hash (same commit, same Lua files), and nothing caches it
      # (hydraPlatforms = [ ]), so a fresh build (CI) failed. Drop this once
      # nixpkgs carries the new hash. nixvim has a nixpkgs of its own; first, so
      # the overlays after it (modules/home/nixvim) see the fixed plugin.
      programs.nixvim.nixpkgs.overlays = lib.mkBefore [
        (_: prev: {
          vimPlugins = prev.vimPlugins.extend (_: p: {
            copilot-lua = p.copilot-lua.overrideAttrs (o: {
              src = o.src.overrideAttrs {
                outputHash = "sha256-/cYfC56DjPKEZagNg/3DP/yDs0bgTHFDPYEVd0JvVys=";
              };
            });
          });
        })
      ];
    };
  };

  # Let the N100s ramp up only under real load: with the default
  # balance_performance, Kubernetes' constant small wakeups keep them near
  # turbo (~70 °C at idle).
  systemd.tmpfiles.rules = [
    "w /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference - - - - balance_power"
  ];

  # The locales the nodes were installed with: changing them restarts nearly
  # every service. Drop this line at a planned reboot.
  i18n.supportedLocales = lib.mkForce [ "en_US.UTF-8/UTF-8" "ja_JP.UTF-8/UTF-8" ];
}
