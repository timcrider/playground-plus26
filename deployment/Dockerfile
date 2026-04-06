###############################################################################
# Playground Plus — Multi-stage Docker Build
###############################################################################

# ---- Build Stage ----
FROM debian:bookworm AS builder

RUN apt-get update && apt-get install -y --no-install-recommends \
        gcc \
        make \
        bash \
        libcrypt-dev \
        libc6-dev \
        procps \
    && rm -rf /var/lib/apt/lists/*

# Copy the full source tree into /app
COPY . /app
WORKDIR /app

# Run non-interactive build
RUN chmod +x deployment/build.sh && bash deployment/build.sh

# ---- Runtime Stage ----
FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
        libcrypt1 \
        procps \
        iproute2 \
        bash \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Copy binaries from build stage
COPY --from=builder /app/bin/talker   /app/bin/talker
COPY --from=builder /app/bin/angel    /app/bin/angel
COPY --from=builder /app/bin/ident_server /app/bin/ident_server
COPY --from=builder /app/bin/intercom /app/bin/intercom

# Copy management scripts
COPY bin/ctl          /app/bin/ctl
COPY bin/boot         /app/bin/boot
COPY bin/backup.code  /app/bin/backup.code
COPY bin/mailer       /app/bin/mailer

# Copy deployment scripts
COPY deployment/entrypoint.sh /app/deployment/entrypoint.sh
COPY deployment/precheck.sh   /app/deployment/precheck.sh
RUN chmod +x /app/deployment/entrypoint.sh /app/deployment/precheck.sh \
             /app/bin/ctl /app/bin/boot /app/bin/backup.code /app/bin/mailer

# Stash defaults for first-run initialization into empty mounts
COPY soft/             /app/defaults/soft/
COPY files/            /app/defaults/files/
COPY doc/              /app/defaults/doc/
COPY help_files/       /app/defaults/help_files/

# Create runtime directories (ephemeral, not mounted)
RUN mkdir -p /app/junk/rebooting /app/logs /app/backup \
    /app/soft /app/files /app/doc /app/help_files

# Talker port + intercom port (port+1)
EXPOSE 7777 7778

ENTRYPOINT ["/app/deployment/entrypoint.sh"]
