{
  pkgs,
  lib,
  stdenv,
  fetchurl,
  rpmextract,
  makeWrapper,
  copyDesktopItems,
  makeDesktopItem,
  jdk17 ? pkgs.jdk17,
  fontconfig,
  glib,
  gtk3,
  libXtst,
  libXrender,
  libXext,
  libX11,
  alsa-lib,
}:

stdenv.mkDerivation rec {
  pname = "sqldeveloper";
  version = "26.2.0-186.2220";

  src = fetchurl {
    url = "https://download.oracle.com/otn_software/java/sqldeveloper/sqldeveloper-${version}.noarch.rpm";
    sha256 = "sha256-8jZrdG9aQrQxRIywdga94cR8KDmMjX5092ZeZ1qz/e4=";
  };

  nativeBuildInputs = [
    rpmextract
    makeWrapper
    copyDesktopItems
  ];

  buildInputs = [
    jdk17
    fontconfig
    glib
    gtk3
    libXtst
    libXrender
    libXext
    libX11
    alsa-lib
  ];

  desktopItems = [
    (makeDesktopItem {
      name = "sqldeveloper";
      exec = "sqldeveloper";
      icon = "sqldeveloper";
      comment = "Oracle SQL Developer";
      desktopName = "Oracle SQL Developer";
      genericName = "Database Client";
      categories = [
        "Development"
        "Database"
      ];
      terminal = false;
    })
  ];

  unpackPhase = ''
    rpmextract $src
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/sqldeveloper $out/bin
    cp -r opt/sqldeveloper/* $out/share/sqldeveloper/

    cat >> $out/share/sqldeveloper/sqldeveloper/bin/sqldeveloper.conf <<EOF
    SetJavaHome ${jdk17}
    AddVMOption -Xmx2G
    AddVMOption -Dsun.java2d.xrender=false
    AddVMOption -Dorg.netbeans.modules.masterfs.watcher.disable=true
    EOF

    makeWrapper $out/share/sqldeveloper/sqldeveloper/bin/sqldeveloper $out/bin/sqldeveloper \
      --prefix PATH : "${lib.makeBinPath [ jdk17 ]}" \
      --prefix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath [
          gtk3
          glib
          fontconfig
          libXtst
          libXrender
          libXext
          libX11
          alsa-lib
        ]
      }" \
      --set JAVA_HOME "${jdk17}" \
      --set-default GDK_BACKEND x11 \
      --set _JAVA_AWT_WM_NONREPARENTING "1"

    install -Dm644 opt/sqldeveloper/icon.png $out/share/icons/hicolor/128x128/apps/sqldeveloper.png

    runHook postInstall
  '';

  meta = with lib; {
    description = "Oracle SQL Developer (GUI for Database Development)";
    homepage = "https://www.oracle.com/database/sqldeveloper/";
    sourceProvenance = with sourceTypes; [ binaryBytecode ];
    license = licenses.unfree;
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
}
