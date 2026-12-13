<div align="center">

<br>
<p>
  <img src="assets/helium.svg" height="64" alt="Helium">
  <img src="assets/plus.svg" height="64" alt="+">
  <img src="https://raw.githubusercontent.com/NixOS/nixos-artwork/master/logo/nix-snowflake-colours.svg" height="64" alt="Nix">
</p>

# helium-nix

A Nix package that runs Helium's official prebuilt AppImage on NixOS.

<p>
  <a href="https://github.com/imputnet/helium-linux/releases/latest"><img src="https://img.shields.io/github/v/release/imputnet/helium-linux?display_name=tag&amp;label=Helium&amp;style=flat-square&amp;labelColor=2F353D&amp;color=3450D1" alt="Latest Helium release"></a>&nbsp;
  <a href="https://github.com/BenJGadd/helium-nix?tab=MIT-1-ov-file"><img src="https://img.shields.io/badge/license-MIT-1A1E24?style=flat-square&amp;labelColor=2F353D" alt="MIT"></a>&nbsp;
  <img src="https://img.shields.io/badge/platform-x86__64--linux-1A1E24?style=flat-square&amp;labelColor=2F353D" alt="x86_64 Linux">&nbsp;
  <a href="https://github.com/imputnet/helium-linux/releases"><img src="https://img.shields.io/badge/binary-official%20release-1A1E24?style=flat-square&amp;labelColor=2F353D" alt="Official release"></a>
</p>

</div>

## Use

```sh
nix run github:BenJGadd/helium-nix
```

As a flake input, on NixOS:

```nix
{
  inputs.helium.url = "github:BenJGadd/helium-nix";
  inputs.helium.inputs.nixpkgs.follows = "nixpkgs"; # optional

  # in a nixosSystem's modules:
  #   helium.nixosModules.default   (adds pkgs.helium)
  #   { environment.systemPackages = [ pkgs.helium ]; }
}
```

Or take only the package: `helium.packages.x86_64-linux.default`, or the overlay
`helium.overlays.default`. Update with `nix flake update helium`.

To start new profiles with settings of your own, give the package Chromium's
`initial_preferences` as an attribute set. Helium reads that file only from its own folder, so
this is the way to set it:

```nix
helium.packages.x86_64-linux.default.override {
  initialPreferences = { helium.services.enabled = true; };
}
```

## Overview

The flake downloads Helium's official AppImage and runs it as it is, inside nixpkgs' AppImage
environment, without recompiling or patching. The only addition is the optional
`initial_preferences` file above.

`update.sh` writes `sources.json`. It holds the pinned release and its sha256, copied from
[Helium's GitHub releases](https://github.com/imputnet/helium-linux/releases).

`tests/vm.nix` must pass for every new release. It boots a NixOS VM and runs Helium in a
Wayland session with no X server. It confirms the version, that Helium chose Wayland on its own,
that WebGL runs on the system's driver through both OpenGL and Vulkan, that every page runs in
Chromium's sandbox, and that a new profile takes its settings from `initial_preferences`.

`.github/workflows/update.yml` runs `update.sh` every hour. For a new release it runs that check
and, if it passes, commits the release and tags it with the Helium version.

Tested on an NVIDIA GPU and Mesa's software drivers (VM test).

## License

The packaging is MIT. Helium is GPL-3.0.

Helium's own binary, packaged by [BenJGadd](https://github.com/BenJGadd); not an official Helium package.

The Helium logo is from [Helium's repository](https://github.com/imputnet/helium). The Nix
snowflake is from [nixos-artwork](https://github.com/NixOS/nixos-artwork), CC BY 4.0.
