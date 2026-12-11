# GaoOS nixpkgs

Custom package collection for GaoOS, providing additional packages and tools not available in upstream nixpkgs.

## Available Packages

- **backplane-host-agent**: Backplane Host Agent for Linux x86-64, Linux ARM64 and Apple Silicon. Run `host_agent start` with `BACKPLANE_HOST_AGENT_CONFIG` pointing to the host’s private config. Set `agent.http_port = 4102` and `agent.http_bind = "127.0.0.1"` for release services. The Update Backplane Host Agent workflow refreshes the pinned release.
- **caddy-with-plugins**: Caddy web server with custom plugins from gsmlg-dev Foundation
- **code-server-latest**: VS Code running on a remote server (v4.115.0)
- **pmbootstrap-new**: Tool to develop and install postmarketOS (v3.6.0)
- **openclaw**: Multi-channel AI gateway (v2026.10.4)
- **secrethub-agent**: SecretHub Agent daemon, prebuilt upstream release (Linux only; updated by `update-secrethub-agent.yml`)
- **ollama** / **ollama-rocm** / **ollama-cuda** / **ollama-vulkan**: Run large language models locally (from upstream nixpkgs, where supported; ROCm/CUDA variants are x86_64-linux only)

## Usage

### Using as a Flake

#### Build a package

```bash
# Build a specific package
nix build .#caddy-with-plugins
nix build .#code-server-latest
nix build .#pmbootstrap-new

# Build the default package (caddy-with-plugins)
nix build
```

#### Run a package without installing

```bash
nix run .#caddy-with-plugins -- --version
nix run .#code-server-latest -- --help
```

#### Add to your flake inputs

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    gaoos-nixpkgs.url = "path:/path/to/gaoos-nixpkgs";
    # Or if hosted on GitHub:
    # gaoos-nixpkgs.url = "github:yourusername/gaoos-nixpkgs";
  };

  outputs = { self, nixpkgs, gaoos-nixpkgs }: {
    # Use in your system configuration
    nixosConfigurations.yourhostname = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        {
          nixpkgs.overlays = [ gaoos-nixpkgs.overlays.default ];
        }
        # Now you can use the packages in your configuration
        # e.g., environment.systemPackages = [ pkgs.caddy-with-plugins ];
      ];
    };
  };
}
```

### Using the Overlay

#### In configuration.nix

```nix
{ config, pkgs, ... }:

{
  nixpkgs.overlays = [
    (import /path/to/gaoos-nixpkgs/overlays/default.nix)
  ];

  environment.systemPackages = with pkgs; [
    caddy-with-plugins
    code-server-latest
    pmbootstrap-new
  ];
}
```

#### In your own flake

```nix
{
  outputs = { self, nixpkgs, gaoos-nixpkgs }: {
    packages.x86_64-linux.default =
      let
        pkgs = import nixpkgs {
          system = "x86_64-linux";
          overlays = [ gaoos-nixpkgs.overlays.default ];
        };
      in
      pkgs.caddy-with-plugins;
  };
}
```

## NixOS Module: OpenClaw

This repo exports a NixOS module for running OpenClaw as a systemd service.

The flake overlay uses Node from this repository's locked nixpkgs input so
OpenClaw's SQLite safety requirement is preserved when the host uses older
nixpkgs. Builds include a gateway startup and health check. Legacy non-flake
overlays must supply a Node runtime with WAL-reset-safe SQLite.

### Enable the service

```nix
{
  inputs.gaoos-nixpkgs.url = "github:Gao-OS/nixpkgs";

  outputs = { self, nixpkgs, gaoos-nixpkgs, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        { nixpkgs.overlays = [ gaoos-nixpkgs.overlays.default ]; }
        gaoos-nixpkgs.nixosModules.openclaw
        {
          services.openclaw = {
            enable = true;
            openFirewall = true;
            port = 18789;
            environmentFile = "/run/secrets/openclaw.env";
            documents = {
              "AGENTS.md" = ''
                # Agents
                You are a helpful assistant.
              '';
              "SOUL.md" = ''
                # Soul
                Be kind and concise.
              '';
            };
          };
        }
      ];
    };
  };
}
```

### Module options

| Option | Default | Description |
|--------|---------|-------------|
| `services.openclaw.enable` | `false` | Enable the OpenClaw gateway service |
| `services.openclaw.package` | `pkgs.openclaw` | Package to use |
| `services.openclaw.port` | `18789` | Gateway TCP port |
| `services.openclaw.bindAddress` | `"127.0.0.1"` | Bind address |
| `services.openclaw.user` | `"openclaw"` | Service user |
| `services.openclaw.group` | `"openclaw"` | Service group |
| `services.openclaw.stateDir` | `"/var/lib/openclaw"` | Mutable state directory |
| `services.openclaw.environmentFile` | `null` | Path to env file with secrets |
| `services.openclaw.documents` | `{}` | Workspace docs (e.g. AGENTS.md, SOUL.md) |
| `services.openclaw.extraEnvironment` | `{}` | Extra env vars |
| `services.openclaw.openFirewall` | `false` | Open the gateway port in the firewall |

### SecretHub Agent NixOS module

`nixosModules.secrethub-agent` re-exports the upstream SecretHub Agent module
from the pinned `secrethub` input and sets its default `package` to this
repository's prebuilt `secrethub-agent`. That input and the package always
point at the same release.

```nix
{
  imports = [ gaoos-nixpkgs.nixosModules.secrethub-agent ];
  services.secrethub-agent = {
    enable = true;
    coreUrl = "https://core.example:4665";
    hostKeyPath = "/etc/ssh/ssh_host_rsa_key";
  };
}
```

To upgrade, run the `Update SecretHub Agent` workflow. It updates the package
version and hashes, changes the `secrethub` input to the same tag, refreshes
`flake.lock`, then builds the package and runs `nix flake check` before
pushing. In the consuming flake, then run `nix flake update gaoos-pkgs`.

## Development

### Adding a New Package

1. Create a directory under `pkgs/` with your package name
2. Add a `default.nix` file with the package definition
3. Add the package to `pkgs/default.nix`:
   ```nix
   {
     # ... existing packages
     my-new-package = pkgs.callPackage ./my-new-package {};
   }
   ```
4. Export it in `flake.nix` under the `packages` output
5. Test the build: `nix build .#my-new-package`

### Updating openclaw

openclaw's `package-lock.json` must be regenerated from the GitHub source (not
the npm tarball), as the tarball strips extension deps and the full dep tree is
needed for the Nix build.

```bash
./scripts/gen-openclaw-lockfile.sh <new-version>
```

Then update `pkgs/openclaw/default.nix` with the new version and hashes
(set each hash to `""` and run `nix build .#openclaw` to get the correct value).

### Testing Changes

```bash
# Check if flake evaluates correctly
nix flake check

# Show package outputs
nix flake show

# Build all packages
nix build .#caddy-with-plugins .#code-server-latest .#pmbootstrap-new .#openclaw
```

## Supported Systems

- x86_64-linux
- aarch64-linux
- x86_64-darwin
- aarch64-darwin

Note: Individual packages may have platform restrictions. Check each package's `meta.platforms` attribute.
