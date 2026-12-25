#!/bin/bash
# Builds the pure part of the Romanian diacritics chooser on Linux: the repository's own source,
# cut where it needs the app (HexWordList's bundle lookup, the AutocorrectEngine extension).
set -e
R=/home/user/workspace/repo
cd /tmp/rosim/swiftcheck
# HexWordList: the class alone, Darwin -> Glibc, no compact `.validb` reader, no bundle.
awk '/^\/\/\/ A language.s own words/ {exit} {print}' $R/ios/HEXShared/Spelling/HexWordList.swift \
  | sed -e 's/^import Darwin$/import Glibc/' \
        -e '/@MainActor static func bundled/,/^    @MainActor private static var loaded/d' \
        -e 's/private let compact: CompactValidWords?/private let compact: Bool? = nil/' \
        -e '/Array("HXVB".utf8)/,/^        } else {$/c\        do {' \
        -e '/self.compact = nil/d' \
        -e 's/compact?.contains(word) ?? (line(of: word) != nil)/line(of: word) != nil/' > HexWordList.swift
awk '/^@MainActor$/ {exit} {print}' "$R/ios/HEXShared/FullKeyboard/Autocorrect/AutocorrectEngine+RomanianDiacritics.swift" \
  | sed -e '/@MainActor static var bundled/d' > RomanianDiacritics.swift
cp "$R/ios/HEXShared/FullKeyboard/Autocorrect/RomanianDiacritics+Endings.swift" Endings.swift
export PATH=/tmp/swift-ro/usr/bin:$PATH
swiftc -O -swift-version 6 HexWordList.swift RomanianDiacritics.swift Endings.swift main.swift -o chooser
