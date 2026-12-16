# Run with nix build --no-link -L -f tests/postgresql-spock.nix
let
  flake = builtins.getFlake (toString ../.);
  inherit (flake.inputs.nixpkgs) lib;
  system = builtins.currentSystem;
  pkgs = flake.legacyPackages.${system};

  evaluate = stateVersion: options: let
    host = lib.nixosSystem {
      inherit system;
      modules = [
        flake.nixosModules.postgresql-spock
        {
          nixpkgs.overlays = [flake.overlays.postgresql-spock];
          system.stateVersion = stateVersion;
          services.postgresqlSpock = {enable = true;} // options;
        }
      ];
    };
  in
    host.config.services.postgresql;

  matches = pg: major:
    pg.package.drvPath
    == pkgs."postgresql_${major}_spock".drvPath
    && pg.dataDir == "/var/lib/postgresql/${major}"
    && map (ext: ext.drvPath) pg.finalPackage.installedExtensions
    == [pkgs.postgresqlPackages_spock."spock_${major}".drvPath];

  pg = evaluate "26.11" {};
in
  assert matches pg "18";
  assert matches (evaluate "26.05" {}) "17";
  assert matches (evaluate "26.05" {package = pkgs.postgresql_18_spock;}) "18";
  assert matches (evaluate "26.11" {package = pkgs.postgresql_17_spock;}) "17";
  assert matches (evaluate "26.11" {package = pkgs.postgresql_16_spock;}) "16";
    pkgs.runCommand "postgresql-spock-test" {nativeBuildInputs = [pg.finalPackage];} ''
      export PGDATA="$TMPDIR/data" PGHOST="$TMPDIR"
      initdb --no-locale -E UTF8
      cat >> "$PGDATA/postgresql.conf" <<EOF
      listen_addresses = '''
      unix_socket_directories = '$PGHOST'
      shared_preload_libraries = '${pg.settings.shared_preload_libraries}'
      wal_level = '${pg.settings.wal_level}'
      track_commit_timestamp = ${lib.boolToString pg.settings.track_commit_timestamp}
      output_plugin_libraries = '${pg.settings.output_plugin_libraries}'
      EOF
      pg_ctl -w start
      trap 'pg_ctl -m fast -w stop' EXIT
      psql -X -v ON_ERROR_STOP=1 -d postgres <<'SQL'
      CREATE EXTENSION spock;
      SELECT * FROM pg_create_logical_replication_slot('spock_test', 'spock_output', true);
      SQL
      touch "$out"
    ''
