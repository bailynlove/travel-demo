#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

if [[ ! -x "$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift" ]]; then
  echo "Xcode Swift toolchain not found at: $DEVELOPER_DIR" >&2
  echo "Install Xcode or set DEVELOPER_DIR to a full Xcode.app developer directory." >&2
  exit 2
fi

cd "$repo_dir"
exec swift test "$@"
