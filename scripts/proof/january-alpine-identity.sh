#!/usr/bin/env bash
# Maintainer-only local smoke; no build, pull, backing services, host mounts or published port.
set -euo pipefail
if [[ "$#" != 2 || ( "$1" != docker && "$1" != podman ) ]]; then
  printf 'usage: %s docker|podman sha256:IMAGE_ID\n' "$0" >&2
  exit 64
fi
engine="$1"
image="$2"
if [[ ! "$image" =~ ^sha256:[0-9a-f]{64}$ ]]; then
  printf 'Expected exact sha256 image ID, not a tag or variable locator\n' >&2
  exit 65
fi
inspect="$("$engine" image inspect --format '{{.Id}}' "$image")"
test "$(printf '%s' "$inspect" | sed 's/^sha256://')" = "$(printf '%s' "$image" | sed 's/^sha256://')"
"$engine" run --pull=never --rm --network=none --read-only --entrypoint python "$image" -c '
import grp, os, pwd
import asyncpg, certifi, greenlet, httptools, ssl, uvloop, yaml
from pathlib import Path
from app.main import app
assert (os.getuid(), os.getgid()) == (101, 102)
assert pwd.getpwuid(101).pw_name == grp.getgrgid(102).gr_name == "january"
assert set(app.openapi()["paths"]) >= {"/live", "/ready"}
assert all(Path("/app", f).is_file() for f in ("LICENSE", "NOTICE"))
assert "alpine" in Path("/etc/os-release").read_text().lower()
roots = ssl.create_default_context(cafile=certifi.where()).get_ca_certs()
assert roots and all(value != "emSign ECC Root CA - G3" for cert in roots for atom in cert["subject"] for key, value in atom if key == "commonName")
print(f"PASS Alpine non-root identity 101:102, stdlib TLS {ssl.OPENSSL_VERSION}; runtime imports and notices present")
'
