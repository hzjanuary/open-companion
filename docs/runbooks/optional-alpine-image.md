# Optional Alpine local evaluation

January's normal Compose path still builds the default Debian Dockerfile. The
default image has unresolved high-severity Debian findings. No January image
is approved for redistribution. Do not treat a source archive as an image
security attestation or deploy an image with an unresolved audit failure.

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
overwrite it with the default Debian build. Do not start an external integration
as part of an offline smoke.

A synthetic amd64 smoke exercised migrations, application readiness and a Redis
connectivity check. This does not verify ARM64, custom host mounts, backup and
restore on the optional runtime, or a live Telegram/provider setup. For those
requirements see the [existing recovery and upgrade guide](self-hosted-upgrades.md).
