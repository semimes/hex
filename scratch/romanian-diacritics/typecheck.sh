#!/bin/bash
# Type-checks the whole Romanian diacritics extension against stubs, and parses the other Swift files touched.
set -e
R=/home/user/workspace/repo; A=$R/ios/HEXShared/FullKeyboard
cd /tmp/rosim/swiftcheck && ./make.sh
export PATH=/tmp/swift-ro/usr/bin:$PATH
swiftc -typecheck -swift-version 6 HexWordList.swift stubs.swift "$A/Autocorrect/AutocorrectEngine+RomanianDiacritics.swift" "$A/Autocorrect/RomanianDiacritics+Endings.swift"
for f in "$A/Autocorrect/AutocorrectEngine.swift" "$A/Engine/FullKeyboardEngine.swift" "$A/Engine/FullKeyboardEngine+LiveWords.swift" "$A/RetroactiveWordRepair.swift" "$@"; do
  swiftc -frontend -parse "$f"
done
echo TYPECHECK_OK
