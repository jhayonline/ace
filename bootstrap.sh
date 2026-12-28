#!/bin/sh
# Builds ace without an ace. Its one package comes straight from GitHub this first time.
set -e
cd "$(dirname "$0")"

if [ ! -e .ace/packages/toml ]; then
    mkdir -p .ace/packages
    git clone --quiet --depth 1 https://github.com/jhayonline/toml .ace/packages/toml
fi

"${ACE_XENITH:-xenith}" build
echo "ace is at $PWD/target/host/debug/$(basename "$PWD")"
