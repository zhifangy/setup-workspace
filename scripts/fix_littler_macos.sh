#!/bin/bash
set -e

# Get setup and script root directory
if [ -z "${SETUP_PREFIX}" ]; then
    echo "SETUP_PREFIX is not set or is empty. Defaulting to \${HOME}/Softwares."
    export SETUP_PREFIX='${HOME}/Softwares'
fi
# Set environment variables
source "$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/utils.sh"
R_LIBS="${R_LIBS:-$(resolve_install_root "$SETUP_PREFIX")/renv}"

for FILE in "${R_LIBS}"/littler/examples/*.r; do
    sed -i '' "s|#!/usr/bin/env r|#!${R_LIBS}/littler/bin/r|" "${FILE}"
done
