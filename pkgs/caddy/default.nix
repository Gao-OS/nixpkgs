{
  stdenv,
  lib,
  fetchurl,
}: let
  caddyArch =
    if stdenv.hostPlatform.system == "x86_64-linux"
    then {
      name = "linux_amd64";
      hash = "sha256-RAJKflz4RXEWLZdaTtSBTfKh9HbY3rnjEBWV1UlPKBg=";
    }
    else if stdenv.hostPlatform.system == "aarch64-linux"
    then {
      name = "linux_arm64";
      hash = "sha256-PeJ1F3IGrXwZRZDsurmuGvAPg1vaJZuCSreKtXqNzqg=";
    }
    else if stdenv.hostPlatform.system == "x86_64-darwin"
    then {
      name = "darwin_amd64";
      hash = "sha256-PVoPizTEaF9sHo3OOtGs38lU8NK5xbthpKOxwin8XuE=";
    }
    else if stdenv.hostPlatform.system == "aarch64-darwin"
    then {
      name = "darwin_arm64";
      hash = "sha256-b+POjBPLtgTVtijnL2GyQUJU3smrfKx341Ow+IIJVwA=";
    }
    else throw "Unsupported platform: ${stdenv.hostPlatform.system}";
in
  stdenv.mkDerivation rec {
    pname = "caddy";
    version = "2.11.9-gsmlg.1";

    src = fetchurl {
      url = "https://github.com/gsmlg-ci/caddy/releases/download/v${version}/caddy_${caddyArch.name}";
      hash = caddyArch.hash;
    };
    dontUnpack = true;
    # The distribution already strips its binaries. Preserve the published bytes.
    dontStrip = true;

    sourceRoot = ".";

    installPhase = ''
      runHook preInstall
      install -m755 -D ${src} $out/bin/caddy
      runHook postInstall
    '';

    doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
    installCheckPhase = ''
      runHook preInstallCheck
      export XDG_CONFIG_HOME="$TMPDIR/config" XDG_DATA_HOME="$TMPDIR/data"
      cmp "$src" "$out/bin/caddy"
      "$out/bin/caddy" list-modules > modules
      grep -Fx http.handlers.forward_proxy modules
      grep -Fx tls.client_auth.verifier.secrethub_client_auth modules
      grep -Fx http.handlers.secrethub_client_auth modules
      ${lib.optionalString stdenv.hostPlatform.isLinux "grep -Fx http.handlers.secrethub_http_auth modules"}
      runHook postInstallCheck
    '';

    meta = with lib; {
      mainProgram = "caddy";
      homepage = "https://github.com/gsmlg-ci/caddy";
      description = "GSMLG CI custom caddy build";
      platforms = [
        "aarch64-linux"
        "x86_64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
    };
  }
