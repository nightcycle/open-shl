#!/bin/sh
set -e
lune run scripts/build/config.lune.luau
sh scripts/build/code-gen.sh
sh scripts/sourcemap.sh
sh scripts/build/install-deps.sh
sh scripts/build/sync.sh
sh scripts/build/style.sh
sh scripts/sourcemap.sh
sh scripts/build/rbxl.sh