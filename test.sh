#!/bin/sh
# Runs the queue and mod tests.
set -eu
cd "$(dirname "$0")"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
swiftc -swift-version 5 -parse-as-library Sources/queue.swift tests/queue_tests.swift -o "$out/queue"
"$out/queue"
node --test tests/mod.test.mjs
