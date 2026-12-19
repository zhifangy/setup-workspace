#!/bin/bash
set -e

# Initialize environment
source "$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/utils.sh" && init_setup
# Set environment variables
INSTALL_PREFIX="${INSTALL_ROOT}/texlive"
if [ "$OS_TYPE" == "macos" ]; then
    TEXLIVE_VERSION=universal-darwin
elif [ "$OS_TYPE" == "rhel8" ]; then
    TEXLIVE_VERSION=x86_64-linux
fi
export PATH=${INSTALL_PREFIX}/bin/${TEXLIVE_VERSION}:${PATH}

# Cleanup old installation
if [ -d "${INSTALL_PREFIX}" ]; then echo "Cleanup old Texlive installation..." && rm -rf "${INSTALL_PREFIX}"; fi

# Install
mkdir -p "${INSTALL_PREFIX}"
wget -q https://mirror.ctan.org/systems/texlive/tlnet/install-tl-unx.tar.gz -P "${INSTALL_PREFIX}"
zcat < "${INSTALL_PREFIX}/install-tl-unx.tar.gz" | tar xf - -C "${INSTALL_PREFIX}"
perl "${INSTALL_PREFIX}"/install-tl-*/install-tl -no-interaction -no-continue \
    --scheme=scheme-small \
    -texdir="${INSTALL_PREFIX}" \
    -texuserdir="${INSTALL_PREFIX}/texmf-user"
# install-tl falls back to scheme-minimal if the scheme does not exist
if [ ! -x "${INSTALL_PREFIX}/bin/${TEXLIVE_VERSION}/pdflatex" ]; then
    echo "ERROR: pdflatex not found after installation. Check the TeX Live scheme." >&2
    exit 1
fi
# Install additional packages for R documentation build
tlmgr install inconsolata

# Use the CTAN redirector instead of the mirror install-tl picked
tlmgr option repository https://mirror.ctan.org/systems/texlive/tlnet

# Cleanup
rm -r "${INSTALL_PREFIX}"/install-tl-*

# Add following lines into .zshrc
echo "
Add following lines to .zshrc:

# TeX Live
export PATH=\"${INSTALL_ROOT_PREFIX}/texlive/bin/${TEXLIVE_VERSION}:\${PATH}\"
"
