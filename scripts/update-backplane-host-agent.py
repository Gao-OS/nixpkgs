"""Print candidate release.json as one line, or nothing when no bump is ready."""

import base64
import hashlib
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path


REPO = "gsmlg-opt/backplane"
PIN = Path("pkgs/backplane-host-agent/release.json")
PLATFORMS = ("linux-x64", "linux-arm64", "macos-arm64")


def version_parts(version):
    if not re.fullmatch(r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}", version):
        raise ValueError(f"Unexpected release version: {version!r}")
    return tuple(map(int, version.split(".")))


def verified_hash(archive):
    checksum = archive.with_name(archive.name + ".sha256").read_text(encoding="ascii")
    # Upstream runs sha256sum on dist/<archive>. Never follow a supplied path.
    match = re.fullmatch(
        r"([0-9a-fA-F]{64}) [ *](?:dist/)?" + re.escape(archive.name) + r"\n?",
        checksum,
    )
    if not match:
        raise ValueError(f"Invalid checksum record for {archive.name}")
    with archive.open("rb") as stream:
        actual = hashlib.file_digest(stream, "sha256").digest()
    if actual != bytes.fromhex(match[1]):
        raise ValueError(f"SHA-256 mismatch for {archive.name}")
    return "sha256-" + base64.b64encode(actual).decode("ascii")


def main():
    current = json.loads(PIN.read_text())["version"]
    release = json.loads(subprocess.check_output(["gh", "api", f"repos/{REPO}/releases/latest"]))
    tag = release["tag_name"]
    if not tag.startswith("v"):
        raise ValueError(f"Unexpected release tag: {tag!r}")
    version = tag[1:]
    if version_parts(version) <= version_parts(current):
        print(f"Latest release {tag} is already covered by pin {current}.", file=sys.stderr)
        return

    archives = {p: f"host_agent-{version}-{p}.tar.gz" for p in PLATFORMS}
    required = [name + suffix for name in archives.values() for suffix in ("", ".sha256")]
    uploaded = {asset["name"] for asset in release["assets"] if asset["state"] == "uploaded"}
    missing = sorted(set(required) - uploaded)
    if missing:
        print(f"Waiting for {tag} attachments: {', '.join(missing)}", file=sys.stderr)
        return

    with tempfile.TemporaryDirectory() as directory:
        args = ["gh", "release", "download", tag, "--repo", REPO, "--dir", directory]
        for name in required:
            args.extend(["--pattern", name])
        subprocess.run(args, check=True, stdout=sys.stderr)
        hashes = {p: verified_hash(Path(directory, name)) for p, name in archives.items()}
    print(json.dumps({"version": version, "hashes": hashes}, separators=(",", ":")))


if __name__ == "__main__":
    main()
