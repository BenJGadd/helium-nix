# Helium's official AppImage, run as it is inside nixpkgs' AppImage environment. sources.json
# says which release.
{
  lib,
  appimageTools,
  fetchurl,
  # Chromium's initial_preferences, as an attribute set: the settings a new profile starts with.
  # Helium reads it only from its own folder, so it is written into the unpacked AppImage. null
  # leaves Helium's own first-run defaults.
  initialPreferences ? null,
}:
let
  source = lib.importJSON ./sources.json;
  inherit (source) version;
  pname = "helium";

  src = fetchurl { inherit (source) url sha256; };

  unpacked = appimageTools.extract {
    inherit pname version src;
    postExtract = lib.optionalString (initialPreferences != null) ''
      cp ${builtins.toFile "initial_preferences" (builtins.toJSON initialPreferences)} \
        $out/opt/helium/initial_preferences
    '';
  };
in
appimageTools.wrapAppImage {
  inherit pname version;
  src = unpacked;

  # The unpacked AppImage, for reading the binary itself, e.g. the Chromium version it carries.
  passthru = { inherit unpacked; };

  # buildFHSEnv puts a tmpfs on /etc and links only a fixed list of host files into it, so
  # /etc/chromium — where NixOS writes managed browser policies — would otherwise be hidden.
  extraBwrapArgs = [
    "--ro-bind-try"
    "/etc/chromium"
    "/etc/chromium"
  ];

  extraInstallCommands = ''
    install -Dm444 ${unpacked}/helium.desktop -t $out/share/applications
    install -Dm444 ${unpacked}/usr/share/icons/hicolor/256x256/apps/helium.png \
      -t $out/share/icons/hicolor/256x256/apps
  '';

  meta = {
    description = "Private, fast and honest web browser based on Chromium (unofficial package of the upstream release)";
    homepage = "https://helium.computer";
    license = lib.licenses.gpl3Only;
    mainProgram = "helium";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
