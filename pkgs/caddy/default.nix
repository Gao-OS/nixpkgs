{
  stdenv,
  lib,
  fetchurl,
}: let
  caddyArch =
    if stdenv.hostPlatform.system == "x86_64-linux"
    then {
      name = "linux_amd64";
      hash = "sha256-IHiSeoQweo1x73lRwmZecb/FGRfSXl9sFmh4wr8I0Co=";
    }
    else if stdenv.hostPlatform.system == "aarch64-linux"
    then {
      name = "linux_arm64";
      hash = "sha256-+/gZO1lP3rnJLsR+k0EqKz4h05Mk4ApG8mCyJiC2i8s=";
    }
    else if stdenv.hostPlatform.system == "x86_64-darwin"
    then {
      name = "darwin_amd64";
      hash = "sha256-XbQQdWpOrJU6+Nst/zrqsJDlwZRgrRdV2qhnPcbgzuU=";
    }
    else if stdenv.hostPlatform.system == "aarch64-darwin"
    then {
      name = "darwin_arm64";
      hash = "sha256-thl9ebIMablCdalMEAR2DLzMGgZ77T8bhMRovicZ4mc=";
    }
    else throw "Unsupported platform: ${stdenv.hostPlatform.system}";
in
  stdenv.mkDerivation rec {
    pname = "caddy";
    version = "2.11.9";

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
      grep -Fx layer4.matchers.quic modules
      grep -Fx vpn modules
      grep -Fx http.handlers.vpn modules
      grep -Fx caddy.packetconns.vpn modules
      grep -Fx http.handlers.forward_proxy modules
      grep -Fx http.handlers.proxy_client modules
      grep -Fx http.handlers.proxy_pac modules
      grep -Fx http.handlers.proxy_server modules
      grep -Fx tls.client_auth.verifier.secrethub_client_auth modules
      grep -Fx http.handlers.secrethub_client_auth modules
      ${lib.optionalString stdenv.hostPlatform.isLinux "grep -Fx http.handlers.secrethub_http_auth modules"}
      # A previous build with the same Caddy version only supported Token.
      "$out/bin/caddy" adapt --config - --adapter caddyfile > /dev/null <<'EOF'
      {
        vpn {
          server test {
            server_names vpn.example.test
            auth_mode mtls
            client_ca_file nodes-ca.pem
            identity laptop {
              client_dns_name laptop.nodes.example.test
              modes tcp
              allowed_cidrs 192.0.2.0/24
              allowed_ports 443
            }
          }
        }
      }
      EOF
      "$out/bin/caddy" validate --config - --adapter caddyfile <<'EOF'
      http://:3128 {
        bind 127.0.0.1
        proxy_client {
          trusted_clients 127.0.0.1/32
          allowed_http_ports 80 1025-65535
          allowed_connect_ports 443
          denied_destination_cidrs 127.0.0.0/8 ::1/128
          upstream http://127.0.0.1:3225
        }
      }
      EOF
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
