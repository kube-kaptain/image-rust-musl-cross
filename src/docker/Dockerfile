# SPDX-License-Identifier: MIT
# Copyright (c) 2025-2026 Kaptain contributors (Fred Cooke)
#
# A Rust toolchain that builds static binaries for linux/amd64 and linux/arm64
# from whichever of the two it is run on, with no emulation: Rust cross
# compiles, and zig stands in as the C compiler and the linker for both.
#
# Everything fetched is pinned, by digest or by checksum, and nothing is
# installed from a package repository, so a rebuild gets the same things.
# When raising a version here, pick one at least two weeks old. For an image
# that means the day it was built, not the day its contents were released.

# --- zig and cargo-zigbuild ----------------------------------------------------
#
# Fetched and unpacked here so the Rust image below needs no tools added to it.
# Both architectures' files are fetched and the one for this build is kept.

FROM docker.io/library/busybox:1.37.0@sha256:5b0da975d434fb4475a57a353c505122dffbe8b066b7414a3a4391e20bc41028 AS fetch

ARG ZIG_VERSION=0.17.1
ARG ZIG_SHA256_X86_64=3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a
ARG ZIG_SHA256_AARCH64=a1546d5646eb184437918d6635ca6b762a0e889eac09cef720ee7a1ed3fe7795

ARG CARGO_ZIGBUILD_VERSION=0.24.1
ARG CARGO_ZIGBUILD_SHA256_X86_64=32581c8e13f27a807bb244aaaac870522f5b51263c766cf77b1a99771ce9fa5c
ARG CARGO_ZIGBUILD_SHA256_AARCH64=70bb4c9cc71a6d16211b9079996e3cd588671053312adeff4d043499ed887601

ADD https://ziglang.org/download/${ZIG_VERSION}/zig-x86_64-linux-${ZIG_VERSION}.tar.xz /fetch/zig-x86_64.tar.xz
ADD https://ziglang.org/download/${ZIG_VERSION}/zig-aarch64-linux-${ZIG_VERSION}.tar.xz /fetch/zig-aarch64.tar.xz
ADD https://github.com/rust-cross/cargo-zigbuild/releases/download/v${CARGO_ZIGBUILD_VERSION}/cargo-zigbuild-x86_64-unknown-linux-gnu.tar.xz /fetch/cargo-zigbuild-x86_64.tar.xz
ADD https://github.com/rust-cross/cargo-zigbuild/releases/download/v${CARGO_ZIGBUILD_VERSION}/cargo-zigbuild-aarch64-unknown-linux-gnu.tar.xz /fetch/cargo-zigbuild-aarch64.tar.xz

RUN set -eu; \
    machine="$(uname -m)"; \
    case "${machine}" in \
      x86_64) zig_sum="${ZIG_SHA256_X86_64}"; cargo_zigbuild_sum="${CARGO_ZIGBUILD_SHA256_X86_64}" ;; \
      aarch64) zig_sum="${ZIG_SHA256_AARCH64}"; cargo_zigbuild_sum="${CARGO_ZIGBUILD_SHA256_AARCH64}" ;; \
      *) echo "No zig or cargo-zigbuild is pinned for ${machine}" >&2; exit 1 ;; \
    esac; \
    echo "${zig_sum}  /fetch/zig-${machine}.tar.xz" | sha256sum -c -; \
    echo "${cargo_zigbuild_sum}  /fetch/cargo-zigbuild-${machine}.tar.xz" | sha256sum -c -; \
    mkdir -p /opt/zig /opt/cargo-zigbuild; \
    unxz -c "/fetch/zig-${machine}.tar.xz" | tar -x -C /opt/zig --strip-components=1; \
    unxz -c "/fetch/cargo-zigbuild-${machine}.tar.xz" | tar -x -C /opt/cargo-zigbuild --strip-components=1; \
    test -x /opt/zig/zig; \
    test -x /opt/cargo-zigbuild/cargo-zigbuild

# --- The builder -----------------------------------------------------------------
#
# This FROM line is where the image's version comes from: the Rust version in
# it, plus a build counter.

FROM docker.io/library/rust:1.100.0-slim-trixie@sha256:24516ae4487ab804e3db145c93f7240e58e225587ab9b7c62ea31a218727bf67

COPY --from=fetch /opt/zig /opt/zig
COPY --from=fetch /opt/cargo-zigbuild/cargo-zigbuild /usr/local/cargo/bin/cargo-zigbuild
COPY --chmod=0755 build-musl-binaries /usr/local/bin/build-musl-binaries

RUN ln -s /opt/zig/zig /usr/local/bin/zig \
    && rustup target add x86_64-unknown-linux-musl aarch64-unknown-linux-musl \
    && zig version \
    && cargo-zigbuild --version

# Built files stay in the container and out of the source folder mounted at
# /work, unless a folder is mounted here to keep them between runs.
ENV CARGO_TARGET_DIR=/target

WORKDIR /work
