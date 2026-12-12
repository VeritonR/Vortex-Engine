#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
case "$(uname -s)" in
    Linux) target=linux ;;
    Darwin) target=mac ;;
    *) echo 'Use this script on Linux or macOS.' >&2; exit 1 ;;
esac
exec haxelib run lime build "$target" -release
