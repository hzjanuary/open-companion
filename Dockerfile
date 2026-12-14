FROM ghcr.io/astral-sh/uv:0.6.5 AS uv

FROM python:3.12.16-slim-bookworm@sha256:44cf1793efa7c7a476bb0f2cff81443f4a072c90c1cb127e2924933daa3e8c64 AS python-base

# Controlled Bookworm comparison only: advance installed packages from the
# official signed Debian repositories without deleting package metadata.
# Keep the independent, unsuppressed HIGH/CRITICAL scan as the release gate.
RUN grep -qx VERSION_CODENAME=bookworm /etc/os-release \
    && apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get -y --no-install-recommends upgrade \
    && dpkg --compare-versions "$(dpkg-query -W -f='${Version}' util-linux)" ge 2.38.1-5+deb12u4 \
    && dpkg --compare-versions "$(dpkg-query -W -f='${Version}' libssl3)" ge 3.0.22-1~deb12u2 \
    && python -c 'import sqlite3, ssl, sys; assert sys.version_info[:3] == (3, 12, 16); print(ssl.OPENSSL_VERSION, sqlite3.sqlite_version)' \
    && rm -rf /var/lib/apt/lists/*

FROM python-base AS builder

COPY --from=uv /uv /uvx /bin/
WORKDIR /app
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy

COPY pyproject.toml uv.lock alembic.ini LICENSE NOTICE ./
RUN uv sync --locked --no-dev --no-install-project

COPY backend ./backend
COPY alembic ./alembic
RUN uv sync --locked --no-dev

FROM python-base AS runtime

RUN groupadd --system january && useradd --system --gid january --create-home january
WORKDIR /app
ENV PATH="/app/.venv/bin:$PATH" PYTHONPATH="/app/backend" PYTHONUNBUFFERED=1

COPY --from=builder --chown=january:january /app/.venv /app/.venv
COPY --chown=january:january LICENSE NOTICE ./
COPY --chown=january:january backend ./backend
COPY --chown=january:january alembic.ini ./
COPY --chown=january:january alembic ./alembic
COPY --chown=january:january scripts/self_host ./self-host

USER january
EXPOSE 8000
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
