{
  lib,
  fetchurl,
  appimageTools,
  installShellFiles,
  nix-update-script,
  protontricks,
  libxcb,
  libX11,
  libXcursor,
  libXrandr,
  libXi,
}:

let
  pname = "jackify";
  version = "0.8.2";

  src = fetchurl {
    url = "https://github.com/Omni-guides/Jackify/releases/download/v${version}/Jackify.AppImage";
    hash = "sha256-YbbMigpv96nTJPdkw8+103CzVhNW8KvSyEIXYfvW52Q=";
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

  profile = ''
    export LD_LIBRARY_PATH="/run/opengl-driver/lib:/run/opengl-driver-32/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    export PATH="/run/current-system/sw/bin''${PATH:+:$PATH}"
  '';

  extraInstallCommands = ''
    install -m 444 -D ${appimageContents}/com.jackify.app.desktop \
      $out/share/applications/com.jackify.app.desktop

    substituteInPlace $out/share/applications/com.jackify.app.desktop \
      --replace-warn 'Exec=AppRun' 'Exec=jackify %u'

    install -m 444 -D ${appimageContents}/com.jackify.app.png \
      $out/share/icons/hicolor/256x256/apps/com.jackify.app.png
  '';

  passthru = {
    updateScript = nix-update-script {
      extraArgs = [
        "--url"
        "https://github.com/Omni-guides/Jackify"
      ];
    };
    updateArgs = [
      "--url"
      "https://github.com/Omni-guides/Jackify"
    ];
  };

  meta = with lib; {
    description = "Wabbajack modlist installer and configurator for Linux";
    homepage = "https://github.com/Omni-guides/Jackify";
    license = licenses.gpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "jackify";
  };
}
