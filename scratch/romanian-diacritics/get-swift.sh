#!/bin/bash
# Swift for Linux, the compiler and runtime only, streamed (the archive is never stored).
cd /tmp/swift-ro
if [ ! -e done ]; then
  curl -sL --retry 3 https://download.swift.org/swift-6.2.1-release/debian12/swift-6.2.1-RELEASE/swift-6.2.1-RELEASE-debian12.tar.gz | tar -xz --strip-components=1 \
    --exclude='*/usr/lib/swift_static*' --exclude='*/usr/bin/lldb*' --exclude='*/usr/lib/liblldb*' --exclude='*/usr/bin/sourcekit-lsp' \
    --exclude='*/usr/lib/libsourcekitdInProc*' --exclude='*/usr/bin/docc' --exclude='*/usr/share/*' --exclude='*/usr/bin/swift-format' \
    --exclude='*/usr/libexec/*' --exclude='*/usr/lib/swift/pm/*' --exclude='*/usr/bin/swift-build*' --exclude='*/usr/bin/swift-package*' \
    --exclude='*/usr/bin/swift-test*' --exclude='*/usr/bin/swift-run*' --exclude='*/usr/lib/python3*' --exclude='*/usr/local/*' \
    --exclude='*/usr/bin/swift-sdk' --exclude='*/usr/bin/swift-experimental-sdk' --exclude='*/usr/bin/swift-help' --exclude='*/usr/bin/plutil' \
    --exclude='*/usr/lib/swift/embedded*' --exclude='*/usr/lib/libIndexStore*' --exclude='*/usr/bin/swift-plugin-server' && touch done
fi
sleep infinity
