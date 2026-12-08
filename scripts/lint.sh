#!/usr/bin/env bash
# Runs luacheck and the busted specs: local tools if both are installed,
# otherwise inside the tests/lint container image (built on first use).
# CI installs the tools natively instead, see .github/workflows/lint.yml.
set -euo pipefail

cd "$(dirname "$0")/.."

if command -v luacheck >/dev/null 2>&1 && command -v busted >/dev/null 2>&1; then
    luacheck .
    exec busted --lua=lua5.1 tests/spec
fi

docker build -q -t critlogforever-luacheck:5.1 -f tests/lint/Dockerfile tests/lint >/dev/null
docker run --rm -v "$PWD":/addon:ro critlogforever-luacheck:5.1 \
    sh -c 'luacheck . && busted --lua=lua5.1 tests/spec'
