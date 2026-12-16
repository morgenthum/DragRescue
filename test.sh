#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 5 Sources/Detection.swift Sources/RecoveryState.swift Sources/Rescue.swift Tests/main.swift -o build/Tests
build/Tests
