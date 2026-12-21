FROM ghcr.io/astral-sh/uv:0.6.5 AS uv

# Linux/amd64 audit candidate. Windows/ARM64 and publishing are outside this test.
# AWS ALAS2023-2026-3582 covers Python 3.12; ALAS2023-2026-3657 covers the Expat RPM.
# Keep the base image digest locked; use the newer signed repository for the patched RPM.
FROM public.ecr.aws/amazonlinux/amazonlinux:2023.12.20261210.0-minimal@sha256:7947ffab94047b754b4a0d487d3423e31ffe098cf404162145d6b0f3ff3ddace AS python-base
RUN dnf --releasever=2023.12.20261218 --setopt=amazonlinux.gpgcheck=1 --setopt=amazonlinux.repo_gpgcheck=1 --setopt=amazonlinux.skip_if_unavailable=0 --setopt=install_weak_deps=0 -y \
        install python3.12-3.12.16-2.amzn2023.0.2 python3.12-libs-3.12.16-2.amzn2023.0.2 expat-2.11.0-1.amzn2023.0.2 ca-certificates libstdc++ \
    && dnf clean all \
    && test "$(rpm -q --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}' python3.12)" = 'python3.12-3.12.16-2.amzn2023.0.2.x86_64' \
    && test "$(rpm -q --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}' expat)" = 'expat-2.11.0-1.amzn2023.0.2.x86_64' \
    && python3.12 -c 'import pyexpat, sqlite3, ssl, sys; assert sys.version_info[:3] == (3, 12, 16); assert pyexpat.version_info == (2, 11, 0); print(ssl.OPENSSL_VERSION, sqlite3.sqlite_version, pyexpat.EXPAT_VERSION)'

FROM python-base AS builder

COPY --from=uv /uv /uvx /bin/
WORKDIR /app
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy UV_PYTHON_DOWNLOADS=never

COPY pyproject.toml uv.lock alembic.ini LICENSE NOTICE ./
RUN uv sync --locked --no-dev --python /usr/bin/python3.12 --no-install-project

COPY backend ./backend
COPY alembic ./alembic
RUN uv sync --locked --no-dev --python /usr/bin/python3.12

FROM python-base AS runtime

RUN command -v getent >/dev/null && ! getent passwd 10001 && ! getent group 10001 \
    && printf '%s\n' 'january:x:10001:' >> /etc/group \
    && printf '%s\n' 'january:x:10001:10001:january:/home/january:/sbin/nologin' >> /etc/passwd \
    && mkdir -p /home/january && chown 10001:10001 /home/january \
    && chmod 0700 /home/january
WORKDIR /app
ENV PATH="/app/.venv/bin:$PATH" PYTHONPATH="/app/backend" PYTHONUNBUFFERED=1 HOME=/home/january

COPY --from=builder --chown=january:january /app/.venv /app/.venv
COPY --chown=january:january LICENSE NOTICE ./
COPY --chown=january:january backend ./backend
COPY --chown=january:january alembic.ini ./
COPY --chown=january:january alembic ./alembic
COPY --chown=january:january scripts/self_host ./self-host

USER january
RUN --network=none python -c 'import alembic, asyncpg, os, pyexpat, redis, uvicorn; assert (os.getuid(), os.getgid()) == (10001, 10001); assert pyexpat.version_info == (2, 11, 0)'
EXPOSE 8000
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
