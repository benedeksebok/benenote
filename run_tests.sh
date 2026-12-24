#!/bin/zsh
# Tests the app (encodings, tabs, session, themes), the Markdown preview and the syntax colouring, at the same time.
# Usage: ./run_tests.sh [work folder]   (kept if given, with screenshots)
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
if [[ -n "${1:-}" ]]; then work="$1"; mkdir -p "$work"; else work=$(mktemp -d); trap 'rm -rf "$work"' EXIT; fi
(swiftc -O -swift-version 5 Sources/{Syntax,LineIndex}.swift Tests/syntax/main.swift -o build/tests_syntax && build/tests_syntax) &
syntax=$!
mkdir -p "$work/preview"
sources=($(ls Sources/*.swift | grep -v main.swift) Tests/Support.swift)
(swiftc -swift-version 5 $sources Tests/preview/main.swift -o build/tests_preview && build/tests_preview "$work/preview") &
preview=$!
result=0
swiftc -swift-version 5 $sources Tests/app/main.swift -o build/tests && build/tests "$work" || result=1
wait $syntax || result=1
wait $preview || result=1
exit $result
