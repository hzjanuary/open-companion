# Optional Alpine local evaluation

The normal Compose build in this checkout uses a pinned Amazon Linux 2023
`linux/amd64` Dockerfile. The historical Debian image candidates did not pass
the high-severity vulnerability gate. No official registry image or ARM64
approval is implied. A source archive is not an image security attestation;
verify the exact image before distribution and do not use one with a failing audit.

The optional Alpine Dockerfile is for isolated Linux amd64 evaluation. It
uses the same locked application dependencies, but its system libraries and
non-root UID/GID differ. Do not point a first Alpine trial at the persistent
volumes, custom host binds or private configuration of an existing deployment.
Take a protected backup before considering a separate upgrade with real data.
Never change host file ownership automatically.

From the reviewed source, build a unique local tag:

```sh
docker build --pull -f Dockerfile.alpine -t january-self-host:alpine-local .
docker image inspect january-self-host:alpine-local \
  --format '{{.Id}} {{.Os}}/{{.Architecture}} {{.Config.User}}'
```

Scan this exact image and retain the unsuppressed results against a fresh
vulnerability database, including findings without an upstream fix. Treat an
incomplete scan as failed verification. A prior result does not cover a fresh
build from mutable package repositories.

For further evaluation, use a new project with disposable PostgreSQL and Redis
and no live bot or provider credentials. The Compose wrapper reads the image
selection from a private raw environment file, not from ambient shell variables.
Use that file with `JANUARY_BACKEND_IMAGE=january-self-host:alpine-local` and check
`config --images` with the documented wrapper before starting the project. Do not
use the stock Compose build step with the optional Alpine tag, because it would
overwrite it with the default Amazon Linux build. Do not start an external integration
as part of an offline smoke.

A synthetic amd64 smoke exercised migrations, application readiness and a Redis
connectivity check. This does not verify ARM64, custom host mounts, backup and
restore on the optional runtime, or a live Telegram/provider setup. For those
requirements see the [existing recovery and upgrade guide](self-hosted-upgrades.md).
