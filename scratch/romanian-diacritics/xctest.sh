#!/bin/bash
# Runs ios/HEXMobileTests/RomanianDiacriticsTests.swift on Linux against the branch's chooser source,
# built as a module named HEX (the pure part: HexWordList and RomanianDiacritics).
set -e
R=/home/user/workspace/repo
cd /tmp/rosim/swiftcheck && ./make.sh
export PATH=/tmp/swift-ro/usr/bin:$PATH
mkdir -p xct && python3 /tmp/rosim/swiftcheck/cut-existing.py && cd xct
swiftc -swift-version 6 -enable-testing -emit-module -emit-library -module-name HEX ../HexWordList.swift ../RomanianDiacritics.swift ../Endings.swift -o libHEX.so
cat > main.swift <<'SWIFT'
import XCTest
XCTMain([testCase([
    ("testWordsOfOneFormShareTheirContexts", RomanianDiacriticsTests.testWordsOfOneFormShareTheirContexts),
    ("testASentencesStartAndEndChoose", RomanianDiacriticsTests.testASentencesStartAndEndChoose),
]), testCase([("testRomanianDiacriticsChooseFromTheWordsAround", ExistingChooserTests.testRomanianDiacriticsChooseFromTheWordsAround)])])
SWIFT
# The test file must type-check as the app builds it (Swift 6); the Linux runner's list of tests needs Swift 5.
swiftc -typecheck -swift-version 6 -I . $R/ios/HEXMobileTests/RomanianDiacriticsTests.swift
swiftc -swift-version 5 -I . -L . -lHEX -Xlinker -rpath -Xlinker '$ORIGIN' $R/ios/HEXMobileTests/RomanianDiacriticsTests.swift Existing.swift main.swift -o runtests
./runtests
