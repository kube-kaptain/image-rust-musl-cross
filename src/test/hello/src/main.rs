// SPDX-License-Identifier: MIT
// Copyright (c) 2025-2026 Kaptain contributors (Fred Cooke)
//
// Says hello and names the architecture it was built for. The word comes from
// C, so a binary that runs proves both compilers and the linker.

use std::env::consts::ARCH;
use std::ffi::CStr;
use std::os::raw::c_char;

extern "C" {
    fn greeting() -> *const c_char;
}

fn main() {
    // The C function returns a string literal: always there, always terminated
    let word = unsafe { CStr::from_ptr(greeting()) };
    println!("{} from {}", word.to_str().expect("the greeting is plain text"), ARCH);
}
