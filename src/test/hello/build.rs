// SPDX-License-Identifier: MIT
// Copyright (c) 2025-2026 Kaptain contributors (Fred Cooke)
//
// Compiles src/greeting.c for the target being built and links it in.
//
// A real project would use the cc crate for this. The test does it by hand so
// that it depends on nothing, and it looks for the C compiler in the same
// place the cc crate does: CC_<target>, with the target's hyphens as
// underscores, and then TARGET_CC. Finding it there is part of what is being
// tested, since that is how cargo-zigbuild hands a project its compiler.

use std::env;
use std::path::PathBuf;
use std::process::Command;

fn main() {
    println!("cargo:rerun-if-changed=src/greeting.c");

    let target = env::var("TARGET").expect("cargo sets TARGET for a build script");
    let named = format!("CC_{}", target.replace('-', "_"));
    let compiler = env::var(&named)
        .or_else(|_| env::var("TARGET_CC"))
        .unwrap_or_else(|_| panic!("no C compiler for {target}: neither {named} nor TARGET_CC is set"));

    let out_dir = PathBuf::from(env::var("OUT_DIR").expect("cargo sets OUT_DIR for a build script"));
    let object = out_dir.join("greeting.o");

    // The value may be a command with arguments, so it is split on spaces
    let mut words = compiler.split_whitespace();
    let program = words.next().expect("the C compiler setting is not empty");
    let status = Command::new(program)
        .args(words)
        .arg("-c")
        .arg("src/greeting.c")
        .arg("-o")
        .arg(&object)
        .status()
        .unwrap_or_else(|error| panic!("could not run the C compiler {program}: {error}"));
    assert!(status.success(), "the C compiler {compiler} failed for {target}");

    println!("cargo:rustc-link-arg={}", object.display());
}
