#!/bin/sh
# Installs the Faber version this project is built with (1.35.0) using
# Faber's official installer, pinned to the commit faberlang.dev documents.
# The installer verifies the release's SHA-256 before installing.
#
#   ./scripts/install-faber.sh                 # into ~/.faber (add ~/.faber/bin to PATH)
#   ./scripts/install-faber.sh --prefix DIR    # anywhere else, e.g. .toolchain
set -eu
INSTALLER="https://raw.githubusercontent.com/faberlang/faber/9d71181be98b8bc0e29684611c9721f9c429c18e/install.sh"
curl -fsSL "$INSTALLER" | sh -s -- --version 1.35.0 "$@"
