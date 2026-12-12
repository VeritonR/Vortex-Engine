#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
exec haxe -cp setup --run Install "$@"
