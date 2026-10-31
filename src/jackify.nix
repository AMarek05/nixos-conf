{
  lib,
  fetchurl,
  appimageTools,
  installShellFiles,
  protontricks,
  libxcb,
  libX11,
  libXcursor,
  libXrandr,
  libXi,
}:

let
  pname = "jackify";
  version = "0.8.1.3";

  src = fetchurl {
    url = "https://github.com/Omni-guides/Jackify/releases/download/v${version}/Jackify.AppImage";
    hash = "sha256-Z3T4Gu3WxnyMOO7kIF/BSXGJfNurmcZULTWCl4rzlTI=";
  };

  appimageContents = appimageTools.extract {
    inherit pname version src;

    postExtract = ''
      substituteInPlace $out/AppRun \
        --replace-fail 'rm -rf "$JACKIFY_HOME/engine"' 'rm -rf "$JACKIFY_HOME/jackify-engine"' \
        --replace-fail 'chmod +x "$JACKIFY_HOME/engine/Extractors/linux-x64/"*' 'chmod +x "$JACKIFY_HOME/jackify-engine/Extractors/linux-x64/"*' \
        --replace-fail 'cp -r "$ENGINE_SOURCE_DIR" "$JACKIFY_HOME/"' 'cp -r --no-preserve=mode "$ENGINE_SOURCE_DIR" "$JACKIFY_HOME/"' \
        --replace-fail 'cp -r "$DOWNGRADER_SOURCE_DIR" "$JACKIFY_HOME/"' 'cp -r --no-preserve=mode "$DOWNGRADER_SOURCE_DIR" "$JACKIFY_HOME/"'

      sed -i '2i export APPIMAGE="$(command -v jackify || echo jackify)"' $out/AppRun
    '';
  };
in
appimageTools.wrapAppImage {
  inherit pname version;
  src = appimageContents;

  nativeBuildInputs = [
    installShellFiles
  ];

  extraPkgs =
    pkgs: with pkgs; [
      libxcb
      libX11
      libXcursor
      libXrandr
      libXi
      libglvnd
      libxkbcommon
      fontconfig
      freetype

      python3
      icu
      zlib
      openssl
      curl
      protontricks
    ];

  extraInstallCommands = ''
    install -m 444 -D ${appimageContents}/com.jackify.app.desktop \
      $out/share/applications/com.jackify.app.desktop

    substituteInPlace $out/share/applications/com.jackify.app.desktop \
      --replace-warn 'Exec=AppRun' 'Exec=jackify %u'

    install -m 444 -D ${appimageContents}/com.jackify.app.png \
      $out/share/icons/hicolor/256x256/apps/com.jackify.app.png
  '';

  meta = with lib; {
    description = "Wabbajack modlist installer and configurator for Linux";
    homepage = "https://github.com/Omni-guides/Jackify";
    license = licenses.gpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "jackify";
  };
}
