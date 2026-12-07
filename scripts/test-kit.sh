#!/usr/bin/env bash
# Runs BreezeKit's unit tests with `swift test`.
# With only the Command Line Tools installed, Swift Testing needs explicit
# framework and library search paths; with full Xcode it works as is.
set -euo pipefail

cd "$(dirname "$0")/../Packages/BreezeKit"

developer_dir="$(xcode-select -p)"
if [[ "$developer_dir" == *CommandLineTools* ]]; then
    frameworks="$developer_dir/Library/Developer/Frameworks"
    libs="$developer_dir/Library/Developer/usr/lib"
    exec swift test \
        -Xswiftc -F"$frameworks" \
        -Xlinker -F"$frameworks" \
        -Xlinker -rpath -Xlinker "$frameworks" \
        -Xlinker -rpath -Xlinker "$libs" \
        "$@"
fi

exec swift test "$@"
