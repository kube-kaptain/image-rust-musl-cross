/* SPDX-License-Identifier: MIT */
/* Copyright (c) 2025-2026 Kaptain contributors (Fred Cooke) */

/* The C half of the test: one function for the Rust half to call. */
const char *greeting(void) {
  return "hello";
}
