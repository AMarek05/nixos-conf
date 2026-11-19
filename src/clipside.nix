{
  lib,
  stdenv,
  fetchurl,
  jdk,
  makeWrapper,
  makeDesktopItem,
  copyDesktopItems,
}:

stdenv.mkDerivation rec {
  pname = "clipside";
  version = "6.40";

  src = fetchurl {
    url = "mirror://sourceforge/clipsrules/CLIPS/${version}/clips_jni_640.tar.gz";
    hash = "sha256-cY/5XGvnhUfRCNgFfpx04IiJuL4AU66GuOQ85OGlpgM=";
  };

  nativeBuildInputs = [
    jdk
    makeWrapper
    copyDesktopItems
  ];

  buildPhase = ''
    runHook preBuild

    gcc -fPIC -shared -O2 \
      -DLINUX=1 \
      -Ilibrary-src \
      -I${jdk}/include \
      -I${jdk}/include/linux \
      library-src/*.c \
      -lm \
      -o libCLIPSJNI.so

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/clipside $out/lib $out/bin

    cp CLIPSIDE.jar CLIPSJNI.jar $out/share/clipside/
    cp libCLIPSJNI.so $out/lib/

    makeWrapper ${jdk}/bin/java $out/bin/clipside \
      --add-flags "-Djava.library.path=$out/lib -jar $out/share/clipside/CLIPSIDE.jar"

    runHook postInstall
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "clipside";
      exec = "clipside";
      desktopName = "CLIPS IDE";
      comment = "Integrated Development Environment for the CLIPS rule-based programming language";
      categories = [
        "Development"
        "IDE"
      ];
    })
  ];

  meta = with lib; {
    description = "Java Swing IDE for the CLIPS rule-based expert system language";
    homepage = "https://www.clipsrules.net/";
    license = licenses.publicDomain;
    platforms = platforms.linux;
    mainProgram = "clipside";
  };
}
