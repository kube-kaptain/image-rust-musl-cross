# Image Rust Musl Cross

A Rust toolchain in an image that builds static binaries for `linux/amd64` and
`linux/arm64` from whichever of the two it is run on.


## Purpose

A multi-platform image build runs each platform's `RUN` steps on that
platform, and where the build machine is not that platform it emulates it.
Compiling Rust under emulation is many times slower than compiling it
natively.

This image avoids that. It compiles for both architectures natively, before
the image build starts, so each platform's Dockerfile only has to copy a
finished binary in. Nothing in the image build then runs under emulation.

The binaries are linked statically against musl, so they run in a `scratch`
image with nothing beside them.


## How It Works

Rust cross compiles out of the box, given a standard library for the target
and a linker for it. The image holds:

- **Rust**, from the official image, with the standard library for
  `x86_64-unknown-linux-musl` and `aarch64-unknown-linux-musl` added
- **zig**, which can compile C and link for either target from either host
- **cargo-zigbuild**, which points cargo at zig for both jobs

Having zig as the C compiler matters as much as having it as the linker. Many
Rust crates compile some C as they build, and with zig that C is cross
compiled as readily as the Rust is.


## Use

Mount a project at `/work` and a folder for the results at `/out`, and name
the binaries wanted:

```
docker run --rm \
  -v "$(pwd):/work" \
  -v "$(pwd)/kaptain-out/binaries:/out" \
  ghcr.io/kube-kaptain/image/image-rust-musl-cross:1.100.0.1 \
  build-musl-binaries my-service
```

That builds in release mode for both architectures and writes:

```
kaptain-out/binaries/linux-amd64/my-service
kaptain-out/binaries/linux-arm64/my-service
```

The folders are named for the platforms, with the slash turned to a hyphen.

Things to know:

- **The build is locked.** The project's `Cargo.lock` decides every version.
  If it is missing or out of step with `Cargo.toml` the build fails; it is
  never rewritten.
- **Cargo builds in `/target` inside the container.** Mount a folder there to
  keep intermediaries between runs.
- **Anything else works too.** `cargo zigbuild --target <target>` is there to
  call directly, and so is plain `cargo`.

In a Kaptain build this is normally done for you by
[layer-rust-musl-cross-build](https://github.com/kube-kaptain/layer-rust-musl-cross-build),
which runs the image before the Docker build and puts each binary in its
platform's build context.


## Versioning

The version is the Rust version in the Dockerfile's last `FROM` line plus a
build counter, so Rust `1.100.0` produces `1.100.0.1`, `1.100.0.2`, etc.

| Tool           | Version | Pinned by                        |
|----------------|---------|----------------------------------|
| Rust           | 1.100.0 | image digest                     |
| zig            | 0.17.1  | checksum, for each architecture  |
| cargo-zigbuild | 0.24.1  | checksum, for each architecture  |

Nothing is installed from a package repository, so a rebuild fetches exactly
the same things.


## Testing

The build runs `.github/bin/test-docker-image.bash` on the images it has just
built. It checks the tools and both targets are in each, then uses the image
for this machine's platform to build the project in `src/test/hello` for both
architectures. It checks each binary is static and built for the right
architecture, and runs the native one.

The test project depends on no crates, so the test fetches nothing. It has
one C file, compiled by hand in its build script, so that the test covers the
C compiler as well as Rust.
