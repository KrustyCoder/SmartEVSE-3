# syntax=docker/dockerfile:1
FROM python:3.10-slim-bookworm AS builder

ARG PLATFORMIO_VERSION=6.1.19
RUN apt-get update \
    && apt-get install -y --no-install-recommends git ca-certificates build-essential \
    && rm -rf /var/lib/apt/lists/* \
    && python -m pip install --no-cache-dir "platformio==${PLATFORMIO_VERSION}"

ENV PLATFORMIO_CORE_DIR=/root/.platformio \
    PLATFORMIO_SETTING_ENABLE_TELEMETRY=no \
    PLATFORMIO_SETTING_CHECK_PLATFORMIO_INTERVAL=0

WORKDIR /workspace/SmartEVSE-3
COPY SmartEVSE-3/ ./

ARG PIO_ENV=low-power-idle
ARG FIRMWARE_VERSION=v0.0.0-combined
ARG DBG=0

# Retain the project's own platform, library and pre-build configuration.
# The cache is private to this project because replace_libraries.py patches
# the framework package in place.
RUN --mount=type=cache,id=smartevse3-platformio,target=/root/.platformio,sharing=locked \
    set -eu; \
    case "$PIO_ENV" in low-power-idle|release) ;; *) echo "Unsupported PIO_ENV: $PIO_ENV" >&2; exit 2;; esac; \
    case "$DBG" in 0|1|2) ;; *) echo "DBG must be 0, 1 or 2" >&2; exit 2;; esac; \
    case "$FIRMWARE_VERSION" in ''|*[!A-Za-z0-9._+-]*) echo "Invalid FIRMWARE_VERSION" >&2; exit 2;; esac; \
    export PLATFORMIO_BUILD_FLAGS="-DVERSION=\\\"$FIRMWARE_VERSION\\\" -DDBG=$DBG"; \
    pio run -e "$PIO_ENV"; \
    build_dir=".pio/build/$PIO_ENV"; \
    test -s "$build_dir/firmware.bin"; \
    mkdir -p /artifacts; \
    cp "$build_dir"/*.bin /artifacts/; \
    cp HowToFlash.txt /artifacts/; \
    printf 'environment=%s\nversion=%s\ndebug=%s\nplatformio=%s\n' "$PIO_ENV" "$FIRMWARE_VERSION" "$DBG" "$PLATFORMIO_VERSION" > /artifacts/build-info.txt; \
    cd /artifacts; sha256sum ./*.bin > SHA256SUMS

# Export only firmware artifacts, not the SDK, source tree or compiler.
FROM scratch AS artifacts
COPY --from=builder /artifacts/ /
