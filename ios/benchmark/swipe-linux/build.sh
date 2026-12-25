#!/bin/bash
# Builds Hex's swipe decoder on Linux, from the keyboard's own sources (README.md).
#
#   build.sh                                       $OUT/swipe-eval, which reads a set of swipes
#   build.sh test <File.swift> <Class> <test>...   compiles one of ios/HEXMobileTests' files
#                                                  against those sources and runs the tests named
#
# SWIFTC names the compiler (default swiftc, 6.2 or later); OUT the build directory
# (default $TMPDIR/hex-swipe-linux). Nothing is written into the repository.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
IOS=$(cd "$HERE/../.." && pwd)
SHARED=$IOS/HEXShared/FullKeyboard
MODELS=$IOS/HEXKeyboard/TypingModel
OUT=${OUT:-${TMPDIR:-/tmp}/hex-swipe-linux}
SWIFTC=${SWIFTC:-swiftc}
mkdir -p "$OUT"

# The decoder imports Darwin and CoreGraphics: on Linux, Glibc and Foundation under those names.
for shim in Darwin CoreGraphics; do
  "$SWIFTC" -emit-module -emit-library -static -parse-as-library -module-name $shim \
    -emit-module-path "$OUT/$shim.swiftmodule" -o "$OUT/lib$shim.a" "$HERE/shims/$shim.swift"
done

# RomanianDiacritics alone: the rest of its file extends AutocorrectEngine, which needs UIKit.
sed '/^@MainActor$/,$d' "$SHARED/Autocorrect/AutocorrectEngine+RomanianDiacritics.swift" \
  | grep -v '@MainActor static var bundled' > "$OUT/RomanianDiacritics.swift"

SOURCES=(
  "$SHARED"/TypingDecoder*.swift "$SHARED"/SwipeDecoder*.swift "$SHARED/SwipeReadings.swift"
  "$SHARED/NeuralLM/TypingLMScoring.swift" "$OUT/RomanianDiacritics.swift" "$HERE/Stubs.swift"
)
FLAGS=(-O -wmo -swift-version 5 -I "$OUT" -L "$OUT")

case "${1:-eval}" in
eval)
  "$SWIFTC" "${FLAGS[@]}" -o "$OUT/swipe-eval" "${SOURCES[@]}" "$HERE/main.swift" -lCoreGraphics -lDarwin
  echo "$OUT/swipe-eval"
  ;;
test)
  file=$2 class=$3
  shift 3
  T=$OUT/tests
  mkdir -p "$T"
  # The sources as a module named HEX, as the tests import it.
  "$SWIFTC" "${FLAGS[@]}" -enable-testing -parse-as-library -emit-module -emit-library -static \
    -module-name HEX -emit-module-path "$T/HEX.swiftmodule" -o "$T/libHEX.a" "${SOURCES[@]}"
  # The path helper the swipe tests share, from the end of SwipeDecoderTests.swift.
  {
    printf 'import CoreGraphics\nimport Foundation\n@testable import HEX\n'
    sed -n '/^enum SwipePath {/,$p' "$IOS/HEXMobileTests/SwipeDecoderTests.swift"
  } > "$T/SwipePath.swift"
  # Linux's XCTest finds no tests by itself.
  {
    echo 'import XCTest'
    echo "let tests: [(String, ($class) -> () throws -> Void)] = ["
    for name in "$@"; do
      echo "    (\"$name\", { test in { try MainActor.assumeIsolated { try test.$name() } } }),"
    done
    echo ']'
    echo 'XCTMain([testCase(tests)])'
  } > "$T/main.swift"
  "$SWIFTC" -Onone -swift-version 5 -I "$T" -I "$OUT" -L "$T" -L "$OUT" -o "$T/run-tests" \
    "$IOS/HEXMobileTests/$file" "$T/SwipePath.swift" "$T/main.swift" -lHEX -lCoreGraphics -lDarwin
  # Bundle.main is the executable's directory: the models and lists beside it.
  for model in "$MODELS"/*; do ln -sf "$model" "$T/"; done
  "$T/run-tests"
  ;;
*)
  echo "usage: build.sh [eval | test <File.swift> <Class> <test>...]" >&2
  exit 2
  ;;
esac
