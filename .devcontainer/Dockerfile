FROM debian:bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
        gcc \
        make \
        bash \
        libcrypt-dev \
        libc6-dev \
        procps \
        iproute2 \
        gdb \
        git \
    && rm -rf /var/lib/apt/lists/*
