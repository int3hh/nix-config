{ pkgs, ... }:

{
  virtualisation.podman = {
    enable = true;

    # Lets containers on the default bridge resolve each other by name.
    # Irrelevant to distrobox, which shares the host network namespace.
    defaultNetwork.settings.dns_enabled = true;
  };

  # Ptyxis discovers podman, distrobox and toolbox containers and offers them
  # in its new-tab menu; distrobox is what actually creates them.
  #
  # podman-compose was here for Dev Containers' dockerComposePath, which
  # vscodium.nix no longer sets -- that extension is gone. Kept only for
  # compose stacks you drive by hand; drop it if you never use compose.
  environment.systemPackages = [
    pkgs.distrobox
    pkgs.podman-compose
  ];
}
