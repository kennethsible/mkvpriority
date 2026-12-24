FROM ghcr.io/astral-sh/uv:python3.14-alpine AS builder
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy
ENV UV_PYTHON_DOWNLOADS=0

WORKDIR /app

RUN --mount=type=cache,target=/root/.cache/uv \
    --mount=type=bind,source=uv.lock,target=uv.lock \
    --mount=type=bind,source=pyproject.toml,target=pyproject.toml \
    uv sync --locked --no-install-project --no-dev --all-extras

FROM python:3.14-alpine
ENV PYTHONUNBUFFERED=1

WORKDIR /app

RUN apk add --no-cache mkvtoolnix

COPY --from=builder /app/.venv /app/.venv
COPY --chmod=755 <<-"EOF" /app/.venv/bin/mkvpriority
#!/app/.venv/bin/python
import sys
from mkvpriority.main import main
if __name__ == '__main__':
    sys.exit(main())
EOF

COPY --chmod=755 <<-"EOF" /bin/healthcheck
#!/bin/sh
set -eu

port="${MKVPRIORITY_WEBHOOK_PORT:-${WEBHOOK_PORT:-}}"
[ -n "$port" ] || exit 0

host="${MKVPRIORITY_WEBHOOK_HOST:-${WEBHOOK_HOST:-127.0.0.1}}"
case "$host" in
    0.0.0.0|::) host="127.0.0.1" ;;
esac

wget -q -T 2 -O /dev/null "http://${host}:${port}/health"
EOF

COPY config.toml mkvpriority.sh pyproject.toml ./
COPY src ./src

ENV MKVPRIORITY_WEBHOOK_HOST=0.0.0.0
ENV MKVPRIORITY_CONFIG_DIR="/config"
ENV PYTHONPATH="/app/src"
ENV PATH="/app/.venv/bin:$PATH"

HEALTHCHECK --interval=10s --timeout=3s --start-period=15s --retries=3 \
    CMD ["/bin/healthcheck"]

ENTRYPOINT ["python", "-m", "mkvpriority.entrypoint"]
