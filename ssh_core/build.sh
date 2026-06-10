#!/bin/bash
set -e

cd "$(dirname "$0")"

echo "Building ssh_core (Rust)..."
. "$HOME/.cargo/env"
cargo build --release

echo "Copying dylib to Flutter app..."
mkdir -p ../app/macos/Frameworks
cp target/release/libssh_core.dylib ../app/macos/Frameworks/
install_name_tool -id @rpath/libssh_core.dylib ../app/macos/Frameworks/libssh_core.dylib

echo "Done. libssh_core.dylib ready at app/macos/Frameworks/"
