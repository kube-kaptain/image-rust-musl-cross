#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2025-2026 Kaptain contributors (Fred Cooke)
#
# test-docker-image.bash - postDockerTests hook: check each built image does
# what it is for.
#
# For every platform built:
#
#   - the tools are there, and both musl targets are installed
#
# And for the platform this machine runs natively:
#
#   - build-musl-binaries builds the test project in src/test/hello for both
#     architectures
#   - each binary is a static executable for its own architecture
#   - the native one runs and says so
#
# Nothing is ever run in the other platform's image. It would run under
# emulation, which is exactly what this image exists to avoid: the compilers
# crash there, and what does run takes many times as long. That image is
# checked by looking at what is in it instead: the files are listed and the
# tools' own headers read, with no process started in it.
#
# Inputs (environment variables):
#   DOCKER_IMAGE_FULL_URI - The image built, without its platform suffix
#   DOCKER_PLATFORM       - The platforms built, comma separated
#   IMAGE_BUILD_COMMAND   - podman or docker (default: docker)
#   OUTPUT_SUB_PATH       - Build output directory (default: kaptain-out)
#
set -euo pipefail

DOCKER_IMAGE_FULL_URI="${DOCKER_IMAGE_FULL_URI:?DOCKER_IMAGE_FULL_URI is required}"
DOCKER_PLATFORM="${DOCKER_PLATFORM:?DOCKER_PLATFORM is required}"
IMAGE_BUILD_COMMAND="${IMAGE_BUILD_COMMAND:-docker}"
OUTPUT_SUB_PATH="${OUTPUT_SUB_PATH:-kaptain-out}"

case "$(uname -m)" in
  x86_64|amd64) native_platform="linux/amd64" ;;
  aarch64|arm64) native_platform="linux/arm64" ;;
  *) native_platform="" ;;
esac

# Fail with a message unless the text holds the line wanted
require_line() {
  local text="$1"
  local wanted="$2"
  local what="$3"
  if ! grep -qx -- "${wanted}" <<< "${text}"; then
    echo "FAILED: ${what}" >&2
    echo "Wanted the line: ${wanted}" >&2
    echo "Got:" >&2
    echo "${text}" >&2
    exit 1
  fi
}

# Fail unless the binary is a static executable for the machine named, going by
# what readelf in the image says of it
require_static_binary() {
  local test_image="$1"
  local output_dir="$2"
  local platform_dir="$3"
  local machine="$4"
  local header
  local segments

  if [[ ! -f "${output_dir}/${platform_dir}/hello" ]]; then
    echo "FAILED: no binary at ${output_dir}/${platform_dir}/hello" >&2
    exit 1
  fi

  header=$("${IMAGE_BUILD_COMMAND}" run --rm -v "${output_dir}:/out" "${test_image}" readelf -h "/out/${platform_dir}/hello")
  if ! grep -q "Machine:.*${machine}" <<< "${header}"; then
    echo "FAILED: ${platform_dir}/hello is not built for ${machine}" >&2
    echo "${header}" >&2
    exit 1
  fi

  # A static binary asks for no program interpreter to load it
  segments=$("${IMAGE_BUILD_COMMAND}" run --rm -v "${output_dir}:/out" "${test_image}" readelf -l "/out/${platform_dir}/hello")
  if grep -q "INTERP" <<< "${segments}"; then
    echo "FAILED: ${platform_dir}/hello is not statically linked" >&2
    echo "${segments}" >&2
    exit 1
  fi

  echo "  ${platform_dir}/hello is a static ${machine} executable"
}

# The machine an ELF file is built for, as the two bytes at offset 18 of its
# header: 3e00 is x86-64 and b700 is AArch64
elf_machine() {
  od -An -tx1 -j18 -N2 "$1" | tr -d ' \n'
}

# Check an image that cannot be run here: one built for the other platform.
# A container is made from it and never started. Its files are listed, and
# the two tools fetched for a named architecture are copied out so that their
# headers can be read. That shows the tools and both targets are there, and
# that the tools are the ones for this image's own architecture.
require_tools_without_running() {
  local test_image="$1"
  local platform="$2"
  local platform_suffix="${platform//\//-}"
  local inspect_dir
  local container
  local wanted_machine
  local wanted
  local found_machine

  inspect_dir="$(pwd)/${OUTPUT_SUB_PATH}/docker-test/${platform_suffix}-inspect"
  mkdir -p "${inspect_dir}"

  case "${platform}" in
    linux/amd64) wanted_machine="3e00" ;;
    linux/arm64) wanted_machine="b700" ;;
    *)
      echo "FAILED: no check is written for platform ${platform}" >&2
      exit 1
      ;;
  esac

  container=$("${IMAGE_BUILD_COMMAND}" create "${test_image}")

  if ! "${IMAGE_BUILD_COMMAND}" export "${container}" | tar -tf - > "${inspect_dir}/files.txt"; then
    "${IMAGE_BUILD_COMMAND}" rm "${container}" > /dev/null
    echo "FAILED: could not list the files in ${test_image}" >&2
    exit 1
  fi

  for wanted in \
    '^usr/local/cargo/bin/rustc$' \
    '^usr/local/cargo/bin/cargo$' \
    '^usr/local/cargo/bin/cargo-zigbuild$' \
    '^opt/zig/zig$' \
    '^usr/local/bin/build-musl-binaries$' \
    '^usr/local/rustup/toolchains/[^/]*/lib/rustlib/x86_64-unknown-linux-musl/lib/' \
    '^usr/local/rustup/toolchains/[^/]*/lib/rustlib/aarch64-unknown-linux-musl/lib/'; do
    if ! grep -q -- "${wanted}" "${inspect_dir}/files.txt"; then
      "${IMAGE_BUILD_COMMAND}" rm "${container}" > /dev/null
      echo "FAILED: ${test_image} has no file matching ${wanted}" >&2
      exit 1
    fi
  done
  echo "  the tools and both musl targets are in it"

  "${IMAGE_BUILD_COMMAND}" cp "${container}:/opt/zig/zig" "${inspect_dir}/zig"
  "${IMAGE_BUILD_COMMAND}" cp "${container}:/usr/local/cargo/bin/cargo-zigbuild" "${inspect_dir}/cargo-zigbuild"
  "${IMAGE_BUILD_COMMAND}" rm "${container}" > /dev/null

  for wanted in zig cargo-zigbuild; do
    found_machine=$(elf_machine "${inspect_dir}/${wanted}")
    if [[ "${found_machine}" != "${wanted_machine}" ]]; then
      echo "FAILED: ${wanted} in ${test_image} is built for machine ${found_machine}, and ${platform} wants ${wanted_machine}" >&2
      exit 1
    fi
  done
  echo "  zig and cargo-zigbuild are the ones built for ${platform}"
}

IFS=',' read -ra platforms <<< "${DOCKER_PLATFORM}"
for platform in "${platforms[@]}"; do
  platform_suffix="${platform//\//-}"
  if [[ "${DOCKER_PLATFORM}" == *,* ]]; then
    test_image="${DOCKER_IMAGE_FULL_URI}-${platform_suffix}"
  else
    test_image="${DOCKER_IMAGE_FULL_URI}"
  fi
  echo "Testing image: ${test_image}"

  if [[ "${platform}" != "${native_platform}" ]]; then
    require_tools_without_running "${test_image}" "${platform}"
    echo "  not this machine's own platform: checked without running anything in it"
    continue
  fi

  tools=$("${IMAGE_BUILD_COMMAND}" run --rm "${test_image}" sh -c 'rustc --version && cargo-zigbuild --version && zig version')
  while IFS= read -r tool_line; do
    echo "  ${tool_line}"
  done <<< "${tools}"

  installed=$("${IMAGE_BUILD_COMMAND}" run --rm "${test_image}" rustup target list --installed)
  require_line "${installed}" "x86_64-unknown-linux-musl" "the amd64 musl target is not installed in ${test_image}"
  require_line "${installed}" "aarch64-unknown-linux-musl" "the arm64 musl target is not installed in ${test_image}"
  echo "  both musl targets are installed"

  # A copy of the test project, so nothing the build writes lands in src/
  work_dir="$(pwd)/${OUTPUT_SUB_PATH}/docker-test/${platform_suffix}"
  mkdir -p "${work_dir}/out"
  cp -R src/test/hello "${work_dir}/project"

  "${IMAGE_BUILD_COMMAND}" run --rm \
    -v "${work_dir}/project:/work" \
    -v "${work_dir}/out:/out" \
    "${test_image}" build-musl-binaries hello

  require_static_binary "${test_image}" "${work_dir}/out" "linux-amd64" "X86-64"
  require_static_binary "${test_image}" "${work_dir}/out" "linux-arm64" "AArch64"

  # The one built for this machine runs here
  if [[ "${platform}" == "linux/amd64" ]]; then
    said_wanted="hello from x86_64"
  else
    said_wanted="hello from aarch64"
  fi
  said=$("${IMAGE_BUILD_COMMAND}" run --rm -v "${work_dir}/out:/out" "${test_image}" "/out/${platform_suffix}/hello")
  require_line "${said}" "${said_wanted}" "the ${platform} binary did not run and say what it should"
  echo "  ${platform_suffix}/hello runs: ${said}"

  echo "Image tests passed for ${platform}"
done
