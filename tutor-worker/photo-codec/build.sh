#!/bin/sh
# Builds ../src/akmedia.wasm (needs Rust with the wasm32-unknown-unknown target, clang and lld)
set -e
cd "$(dirname "$0")"
here=$(pwd)
export CC_wasm32_unknown_unknown=clang AR_wasm32_unknown_unknown=${AR:-llvm-ar}
export CFLAGS_wasm32_unknown_unknown="-O3 -msimd128 -mbulk-memory -mnontrapping-fptoint -DEMSCRIPTEN -D__SSE__=1 -D__SSE2__=1 -DWEBP_HAVE_SSE2 -isystem $here/sys -Wno-unused-command-line-argument -w"
export RUSTFLAGS="-C target-feature=+simd128,+bulk-memory,+nontrapping-fptoint -C link-arg=--max-memory=92274688 -C link-arg=-zstack-size=1048576"
cargo build --release --target wasm32-unknown-unknown
cp "${CARGO_TARGET_DIR:-target}/wasm32-unknown-unknown/release/akmedia.wasm" "${1:-../src/akmedia.wasm}"
