#!/usr/bin/env bash
# One-shot proof for the pinned optional Alpine image; hosted ARM only.
set -Eeuo pipefail
test "${GITHUB_ACTIONS:-}" = true
test "${PROOF_RUNNER_ARCH:-}" = ARM64
test "$(uname -m)" = aarch64
case "$(docker info --format '{{.Architecture}}')" in aarch64|arm64) ;; *) exit 1 ;; esac
test "$(git rev-parse HEAD)" = "$GITHUB_SHA"
test "$(git diff-tree --no-commit-id --name-only -r HEAD)" = "$(printf '%s\n' .github/workflows/january-alpine-native-arm64-proof.yml scripts/proof/january-alpine-identity.sh scripts/proof/january-alpine-native-arm64.sh)"
candidate="$(git rev-parse HEAD^)"
tree="$(git rev-parse "$candidate^{tree}")"
test "$tree" = b9351e6981864c77f94d22eb40a74b4207ed2ce2
test "$(git rev-parse "$candidate^")" = 72de1826c6ae9b6c4862aacd23ed38fb7909c142
test "$(sha256sum scripts/proof/january-alpine-identity.sh | cut -d' ' -f1)" = 40b5c757226021df6f4cb08b6303e15933b776b627f2b2aed15cdc0f4a83d372
root="$RUNNER_TEMP/january-alpine-arm64-proof"
mkdir -p "$root/evidence" "$root/source" "$root/scanner" "$root/cache"
out="$root/evidence"
harness="$PWD/scripts/proof/january-alpine-identity.sh"
git archive "$candidate" | tar --extract --same-permissions -C "$root/source"
cd "$root/source"
python3 scripts/public_release/validate.py --root "$PWD" | tee "$out/source-validation.txt"
printf 'source_sha=%s\nsource_tree=%s\nworkflow_sha=%s\nrunner_arch=%s\n' "$candidate" "$tree" "$GITHUB_SHA" "$PROOF_RUNNER_ARCH" > "$out/source-identity.txt"
sha256sum Dockerfile.alpine uv.lock >> "$out/source-identity.txt"
image="january-optional-arm64-proof:$GITHUB_RUN_ID-$GITHUB_RUN_ATTEMPT"
name="january-arm64-$GITHUB_RUN_ID-$GITHUB_RUN_ATTEMPT"
docker build --pull --no-cache --platform linux/arm64 --file Dockerfile.alpine --tag "$image" .
img_id="$(docker image inspect --format '{{.Id}}' "$image")"
test "$(docker image inspect --format '{{.Os}}/{{.Architecture}}' "$img_id")" = linux/arm64
docker run --rm --pull=never --network=none --read-only --entrypoint python "$img_id" -c 'import platform; assert platform.machine() == "aarch64"'
printf 'image_id=%s\nplatform=linux/arm64\n' "$img_id" > "$out/image-identity.txt"
bash "$harness" docker "$img_id" | tee "$out/runtime-identity-tls.txt"
docker run --rm --pull=never --network=none --read-only --entrypoint apk "$img_id" info -v | sort > "$out/apk-package-versions.txt"
net="$name"
pg="$name-db"
redis="$name-redis"
api="$name-api"
migrate="$name-migrate"
cleanup() {
  status=$?
  trap - EXIT
  for target in "$api" "$migrate" "$redis" "$pg"; do
    if docker container inspect "$target" >/dev/null 2>&1; then docker rm --force --volumes "$target" >/dev/null || status=1; fi
  done
  if docker network inspect "$net" >/dev/null 2>&1; then docker network rm "$net" >/dev/null || status=1; fi
  echo "cleanup_exit=$status" | tee "$out/cleanup.txt"
  exit "$status"
}
trap cleanup EXIT
docker network create --internal "$net" > /dev/null
docker network inspect --format '{{.Internal}}' "$net" | grep -Fx true
pg_img='docker.io/library/postgres@sha256:5b14fc9616acf889e2ed93fb21c5c74a2dbc905ee73950a5bae31a0f6c81f5ce'
redis_img='docker.io/library/redis@sha256:52d1ea8a654b10f06af3ecda4e9dbcd035c7868b5c49ee7975de917f81de13db'
for fixture in "$pg_img" "$redis_img"; do
  docker pull --platform linux/arm64 "$fixture"
  test "$(docker image inspect --format '{{.Os}}/{{.Architecture}}' "$fixture")" = linux/arm64
done
printf '%s\n%s\n' "$pg_img" "$redis_img" > "$out/fixture-image-ids.txt"
docker run --pull=never -d --name "$pg" --network "$net" --network-alias db \
  -e POSTGRES_DB=january_local_probe -e POSTGRES_USER=january_local_probe \
  -e POSTGRES_PASSWORD=synthetic_not_production "$pg_img" > /dev/null
docker run --pull=never -d --name "$redis" --network "$net" --network-alias redis "$redis_img" > /dev/null
for i in $(seq 1 40); do
  if docker exec "$pg" pg_isready -h 127.0.0.1 -U january_local_probe -d january_local_probe >/dev/null \
       && docker exec "$redis" redis-cli ping | grep -Fxq PONG; then break; fi
  if [[ $i = 40 ]]; then echo 'synthetic dependencies did not become ready'; exit 1; fi
  sleep 2
done
envs=(
  -e JANUARY_ENVIRONMENT=local
  -e JANUARY_DATABASE_HOST=db
  -e JANUARY_DATABASE_NAME=january_local_probe
  -e JANUARY_DATABASE_USER=january_local_probe
  -e JANUARY_DATABASE_PASSWORD=synthetic_not_production
  -e JANUARY_REDIS_URL=redis://redis:6379/0
  -e JANUARY_RATE_LIMIT_ENABLED=true
  -e JANUARY_TELEGRAM_ENABLED=false
  -e JANUARY_TELEGRAM_DELIVERY_MODE=disabled
  -e JANUARY_LLM_ENABLED=false
  -e JANUARY_OUTBOUND_DELIVERY_ENABLED=false
)
docker run --pull=never --rm --name "$migrate" --network "$net" "${envs[@]}" --entrypoint alembic "$img_id" upgrade 0026_conversation_feedback 2>&1 | tee "$out/migrations.txt"
test "$(grep -c "Running upgrade " "$out/migrations.txt")" = 26
docker exec "$pg" psql -U january_local_probe -d january_local_probe -tAc 'SELECT version_num FROM alembic_version' | tee "$out/alembic-head.txt" | grep -Fx 0026_conversation_feedback
docker run --pull=never -d --name "$api" --network "$net" "${envs[@]}" "$img_id" > /dev/null
for i in $(seq 1 40); do
  if docker exec "$api" python -c 'import json, urllib.request; paths=("/live","/ready"); print(json.dumps({p:json.load(urllib.request.urlopen("http://127.0.0.1:8000"+p,timeout=2)) for p in paths},sort_keys=True))' > "$out/live-ready.json" 2> "$root/probe.log"; then break; fi
  if [[ $i = 40 ]]; then tail -10 "$root/probe.log"; docker logs --tail 20 "$api"; exit 1; fi
  sleep 2
done
python3 - "$out/live-ready.json" <<'PY'
import json,sys
j=json.load(open(sys.argv[1]))
assert j["/live"]["status"]=="ok" and j["/ready"]["status"]=="ok" and j["/ready"]["database"]["status"]=="ok" and j["/ready"]["redis"]["status"]=="ok", j
print(json.dumps(j,sort_keys=True))
PY
# Drop test fixtures immediately, preserving the exact image and diagnostics.
for target in "$api" "$redis" "$pg"; do docker rm --force --volumes "$target" >/dev/null; done
docker network rm "$net" >/dev/null

for target in "$api" "$migrate" "$redis" "$pg"; do
  if docker container inspect "$target" >/dev/null 2>&1; then exit 1; fi
done
if docker network inspect "$net" >/dev/null 2>&1; then exit 1; fi
echo cleanup_exit=0 | tee "$out/cleanup.txt"
trap - EXIT
docker image save --output "$root/image.tar" "$image"
( cd "$root"; sha256sum image.tar ) > "$out/image-archive-sha256.txt"
scanner_name=trivy_0.77.0_Linux-ARM64.tar.gz
releases=https://github.com/aquasecurity/trivy/releases/download/v0.77.0
curl -fsSL --retry 2 --max-time 120 "$releases/$scanner_name" -o "$root/scanner/$scanner_name"
curl -fsSL --retry 2 --max-time 60 "$releases/trivy_0.77.0_checksums.txt" -o "$root/scanner/trivy_0.77.0_checksums.txt"
(
  cd "$root/scanner"
  printf '%s  %s\n' fd74c0251b136a68532f1cdbe38c3a52c2da1b4f11b0b81f643babfbc36ca595 "$scanner_name" 8bae635124385ea8e63dfbf5308ea30df8de6326a01be38368360b67de65977a trivy_0.77.0_checksums.txt | sha256sum -c - | tee "$out/scanner-checksums.txt"
  grep -E "  $scanner_name$" trivy_0.77.0_checksums.txt | sha256sum -c -
  tar --extract -zf "$scanner_name" trivy
)
trivy="$root/scanner/trivy"
"$trivy" --version | tee "$out/trivy-version.txt"
"$trivy" image --cache-dir "$root/cache" --db-repository public.ecr.aws/aquasecurity/trivy-db:2 --download-db-only --no-progress
cp "$root/cache/db/metadata.json" "$out/db-metadata.json"
python3 - "$out/db-metadata.json" <<'PY'
from datetime import datetime, UTC
import json, sys
m = json.load(open(sys.argv[1]))
now = datetime.now(UTC)
assert m["Version"] == 2 and datetime.fromisoformat(m["UpdatedAt"]) <= now < datetime.fromisoformat(m["NextUpdate"]), m
PY
flags=(--input "$root/image.tar" --cache-dir "$root/cache" --skip-db-update --offline-scan --parallel 1)
"$trivy" image "${flags[@]}" --scanners vuln --format json --output "$out/vulnerabilities.json"
"$trivy" image "${flags[@]}" --format cyclonedx --output "$out/image.sbom.cdx.json"
"$trivy" image "${flags[@]}" --scanners license --format json --output "$out/image.licenses.json"
python3 - "$out" "$img_id" "$candidate" <<'PY'
import collections, json, pathlib, re, sys, tomllib
p = pathlib.Path(sys.argv[1])
image, sha = sys.argv[2:]
load = lambda n: json.loads((p / n).read_text())
v, s, l = map(load, ("vulnerabilities.json", "image.sbom.cdx.json", "image.licenses.json"))
assert v["ArtifactType"] == "container_image" and v["Metadata"]["ImageID"] == l["Metadata"]["ImageID"] == image
assert v["Metadata"]["ImageConfig"]["architecture"] == "arm64" and v["Metadata"]["OS"]["Family"] == "alpine"
assert {"os-pkgs", "lang-pkgs"} <= {r["Class"] for r in v["Results"]}
assert {x["name"]: x["value"] for x in s["metadata"]["component"]["properties"]}["aquasecurity:trivy:ImageID"] == image
norm = lambda n: re.sub(r"[-_.]+", "-", n).lower()
observed = {(norm(c["name"]), c["version"]) for c in s["components"] if c.get("purl", "").startswith("pkg:pypi/")}
locked = {(norm(x["name"]), x["version"]) for x in tomllib.loads(pathlib.Path("uv.lock").read_text())["package"]}
review = json.loads(pathlib.Path("docs/validation/OSS-001-python-licenses.json").read_text())
runtime = {(norm(x["name"]), x["version"]) for x in review["components"] if "runtime" in x["scope"]} - {("colorama", "0.4.6")}
assert len(runtime) == 32 and runtime <= locked
assert observed & locked == runtime and observed - runtime == {("pip", "25.0.1")}
c = collections.Counter(x["Severity"] for r in v["Results"] for x in r.get("Vulnerabilities", []))
result = {"image_id": image, "source_sha": sha, "architecture": "linux/arm64", "severities": dict(c), "runtime_lock_count": len(runtime), "components": len(s["components"]), "license_clearance": "NOT_AN_APPROVAL"}
(p / "summary.json").write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
if c["HIGH"] or c["CRITICAL"]:
    sys.exit("NO-GO: unsuppressed HIGH/CRITICAL findings")
PY
(cd "$out"; sha256sum ./*.json > report-checksums.txt)
