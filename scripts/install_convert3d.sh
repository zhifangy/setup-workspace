#!/bin/bash
set -e

# Initialize environment
source "$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/utils.sh" && init_setup
# Set environment variables
INSTALL_PREFIX="${INSTALL_ROOT}/convert3d"
C3D_VERSION=${C3D_VERSION:-1.4.6}


if [ "$OS_TYPE" == "macos" ]; then
# Cleanup old installation
if [ -d "${INSTALL_PREFIX}" ]; then rm -rf "${INSTALL_PREFIX}"; fi

# Install
echo "Installing Convert3D from SourceForge..."
mkdir -p "${INSTALL_PREFIX}"
wget -q "https://downloads.sourceforge.net/project/c3d/c3d/Experimental/c3d-${C3D_VERSION}-MacOS-arm64.dmg" \
    -P "${INSTALL_PREFIX}"
7zz x "${INSTALL_PREFIX}/c3d-${C3D_VERSION}-MacOS-arm64.dmg" -o"${INSTALL_PREFIX}/" \
    "c3d-${C3D_VERSION}-MacOS-arm64/Convert3DGUI.app" > /dev/null
mv "${INSTALL_PREFIX}/c3d-${C3D_VERSION}-MacOS-arm64/Convert3DGUI.app" "${INSTALL_PREFIX}/Convert3DGUI.app"

# Cleanup
rm "${INSTALL_PREFIX}/c3d-${C3D_VERSION}-MacOS-arm64.dmg"
rm -r "${INSTALL_PREFIX}/c3d-${C3D_VERSION}-MacOS-arm64"

# Add following lines into .zshrc
echo "
Add following lines to .zshrc:

# Convert3D
export PATH=\"${INSTALL_ROOT_PREFIX}/convert3d/Convert3DGUI.app/Contents/bin:\${PATH}\"
"


elif [ "$OS_TYPE" == "rhel8" ]; then
# Check Pixi installation
command -v pixi &> /dev/null || { echo "Error: Pixi is not installed or not included in the PATH." >&2; exit 1; }

# Cleanup old installation
if [ -d "${INSTALL_PREFIX}" ]; then echo "Cleanup old Convert3D installation..." && rm -rf "${INSTALL_PREFIX}"; fi

# Install
echo "Installing convert3d ..."
pixi init "${INSTALL_PREFIX}"
# Match the ITK version convert3d 1.4.2 was built against to avoid factory version warnings
pixi add --manifest-path "${INSTALL_PREFIX}/pixi.toml" "convert3d>=1.4.2" "libitk==5.4.0"
pixi install --manifest-path "${INSTALL_PREFIX}/pixi.toml"

# Symlink binary files
mkdir -p "${INSTALL_PREFIX}/bin"
FILE_LIST=$(grep -h -v "_path" "${INSTALL_PREFIX}/.pixi/envs/default/conda-meta"/convert3d* | grep -o "bin/.*[A-Z|a-z|0-9]")
while IFS='' read -r p; do
    ln -s "${INSTALL_PREFIX}/.pixi/envs/default/${p}" "${INSTALL_PREFIX}/${p}"
done < <(printf '%s\n' "$FILE_LIST")

# Add following lines into .zshrc
echo "
Add following lines to .zshrc:

# Convert3d
export PATH=\"${INSTALL_ROOT_PREFIX}/convert3d/bin:\${PATH}\"
"
fi
