{
  lib,
  fetchurl,
  appimageTools,
}:
let
  inherit (appimageTools) extract wrapAppImage;

  pname = "f95-library";
  version = "1.9.6";

  src = fetchurl {
    url = "https://f95zone.to/library-app/F95zone-Library-${version}-x86_64.AppImage?r=5";
    hash = "sha256-PGs1sl9IG3b8+GgbL/hfwV3Y7n5xF+QtK9yVf9sovKA=";
  };

  contents = extract {
    inherit pname version src;
  };

in
wrapAppImage {
  inherit pname version contents;

  extraInstallCommands = ''
    install -m 444 -D "${contents}/usr/share/applications/F95zone Library.desktop" $out/share/applications/${pname}.desktop

    substituteInPlace $out/share/applications/${pname}.desktop \
      --replace-fail 'Exec=f95zone-library' 'Exec=${pname} %u'

    cp -r ${contents}/usr/share/icons $out/share/
  '';
}
