{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  coreutils,
  gawk,
  gnugrep,
  gnused,
  ncurses,
  openssl,
  zlib,
}: let
  release = lib.importJSON ./release.json;
  platform = {
    x86_64-linux = "linux-x64";
    aarch64-linux = "linux-arm64";
  }.${stdenv.hostPlatform.system};
in
  stdenv.mkDerivation {
    pname = "backplane-host-agent";
    inherit (release) version;
    src = fetchurl {
      url = "https://github.com/gsmlg-opt/backplane/releases/download/v${release.version}/host_agent-${release.version}-${platform}.tar.gz";
      hash = release.hashes.${platform};
    };

    nativeBuildInputs = [autoPatchelfHook makeWrapper];
    buildInputs = [ncurses openssl zlib stdenv.cc.cc.lib];
    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      root=$out/libexec/host_agent
      mkdir -p "$root" "$out/bin"
      cp -r bin erts-* lib releases "$root/"
      makeWrapper "$root/bin/host_agent" "$out/bin/host_agent" \
        --prefix PATH : "${lib.makeBinPath [coreutils gawk gnugrep gnused]}" \
        --run 'export RELEASE_TMP="''${RELEASE_TMP:-''${XDG_RUNTIME_DIR:-''${XDG_CACHE_HOME:-$HOME/.cache}}/backplane-host-agent}"'
      runHook postInstall
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      export RELEASE_TMP="$TMPDIR/host-agent-runtime"
      "$out/bin/host_agent" version | grep -Fx "host_agent ${release.version}"
      "$out/bin/host_agent" eval '32 = byte_size(:crypto.hash(:sha256, "host-agent-check"))'
      runHook postInstallCheck
    '';

    meta = {
      description = "Backplane Host Agent with the upstream Erlang runtime";
      homepage = "https://github.com/gsmlg-opt/backplane";
      mainProgram = "host_agent";
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode binaryBytecode];
      platforms = ["x86_64-linux" "aarch64-linux"];
    };
  }
