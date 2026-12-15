#!/bin/bash
set -e

# Initialize environment
source "$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/utils.sh" && init_setup


if [ "$OS_TYPE" == "macos" ]; then
# Install Homebrew
if [ -x "/opt/homebrew/bin/brew" ]; then
    echo "Homebrew is already installed."
    # check if /opt/homebrew/bin is in the PATH
    if ! echo "$PATH" | grep -q "/opt/homebrew/bin"; then
        echo "However, /opt/homebrew/bin is not in the \$PATH."
        echo "Temporarily adding it to \$PATH. Please modify the shell profile file to make it persistent."
    fi
else
    echo "Homebrew is not installed. Installing Homebrew ..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi
eval "$(/opt/homebrew/bin/brew shellenv)"

# Install yq for YAML parsing and macFUSE before rclone-mac and sshfs-mac
brew list --formula yq &> /dev/null || brew install yq
brew list --cask macfuse &> /dev/null || brew install --cask macfuse

# Read formulae and casks from the same list
dependencies=$(yq -r '.dependencies[]' "${SCRIPT_ROOT_PREFIX}/misc/systools_macos.yml")
installed_packages=$(brew list --full-name -1)

# Allow unversioned dependencies to match installed versions such as python@3.13
missing_packages=()
while IFS= read -r p; do
    if ! grep -Eq "^${p}(@.*)?$" <<< "$installed_packages"; then
        missing_packages+=("$p")
    fi
done <<< "$dependencies"

if [ "${#missing_packages[@]}" -gt 0 ]; then
    echo "Installing missing dependencies: ${missing_packages[*]} ..."
    brew install "${missing_packages[@]}"
fi

# Cleanup
brew cleanup

# Add following lines into .zshrc
echo "
Add following line to .zshrc

# Homebrew
eval \"\$(/opt/homebrew/bin/brew shellenv)\"
FPATH=\"\$(brew --prefix)/share/zsh/site-functions:\${FPATH}\"

# Load the Zsh completion system
autoload -Uz compinit
compinit
# Load Zsh's Bash compatibility layer (for bash-style scripts)
autoload -Uz bashcompinit
bashcompinit

# Pixi
export PIXI_HOME=\"${INSTALL_ROOT_PREFIX}/pixi\"
export PIXI_CACHE_DIR=\"\${PIXI_HOME}/cache\"
export PATH=\"\${PIXI_HOME}/bin:\${PATH}\"
eval \"\$(pixi completion --shell zsh)\"

# Starship
eval \"\$(starship init zsh)\"

# bat
export BAT_THEME=\"Dracula\"

# fzf
# set up fzf key bindings and fuzzy completion
source <(fzf --zsh)

# Direnv
eval \"\$(direnv hook zsh)\"

# Alias
alias rclone=\"rclone-mac\"
# lsd
alias ll=\"lsd -l\"
alias la=\"lsd -a\"
alias lla=\"lsd -la\"
alias lt=\"lsd --tree\"
alias llsize=\"lsd -l --total-size\"
# fzf
alias preview=\"fzf --preview 'bat --color=always --style=numbers --line-range=:500 {}'\"
"


elif [ "$OS_TYPE" == "rhel8" ]; then
# Set environment variables
export PIXI_HOME="$(eval "echo ${INSTALL_ROOT_PREFIX}/pixi")"
export \
    PIXI_CACHE_DIR="${PIXI_HOME}/cache" \
    PIXI_NO_PATH_UPDATE=1
SYSTOOLS_DIR="$(eval "echo ${INSTALL_ROOT_PREFIX}/pixi/envs/systools")"

# Install Pixi
if [ -x "${PIXI_HOME}/bin/pixi" ]; then
    echo "Pixi is already installed. Try self-update ..."
    "${PIXI_HOME}/bin/pixi" self-update --no-release-note
else
    echo "Installing Pixi ..."
    (set -o pipefail; curl -fsSL https://pixi.sh/install.sh | bash)
fi
PATH="${PIXI_HOME}/bin:${PATH}"

# Cleanup old installation
if [ -d "${SYSTOOLS_DIR}" ]; then
    echo "Cleanup old environment ${SYSTOOLS_DIR}..."
    rm -rf "${SYSTOOLS_DIR}"
fi

# Parse the manifest
manifest="${SCRIPT_ROOT_PREFIX}/misc/systools_rhel8.yml"
dependencies=$(pixi exec --spec go-yq -- yq -er '.dependencies[]' "$manifest")
channel_names=$(pixi exec --spec go-yq -- yq -er '.channels[]' "$manifest")
mapfile -t pkgs <<< "$dependencies"
channels=()
while IFS= read -r channel; do
    channels+=("-c" "$channel")
done <<< "$channel_names"

# Create systools environment
echo "System tools environment location: ${SYSTOOLS_DIR}"
pixi global install -e systools "${channels[@]}" "${pkgs[@]}"
cp "${SCRIPT_ROOT_PREFIX}/scripts/activate_systools.sh" \
    "${SCRIPT_ROOT_PREFIX}/scripts/deactivate_systools.sh" "${SYSTOOLS_DIR}/"

# Add following lines into .zshrc
echo "
Add following line to .zshrc

# Load the Zsh completion system
autoload -Uz compinit
compinit
# Load Zsh's Bash compatibility layer (for bash-style scripts)
autoload -Uz bashcompinit
bashcompinit

# Pixi
export PIXI_HOME=\"${INSTALL_ROOT_PREFIX}/pixi\"
export PIXI_CACHE_DIR=\"\${PIXI_HOME}/cache\"
export PATH=\"\${PIXI_HOME}/bin:\${PATH}\"
eval \"\$(pixi completion --shell zsh)\"

# Systools
export SYSTOOLS_ENV=\"systools\"
export SYSTOOLS_DIR=\"${INSTALL_ROOT_PREFIX}/pixi/envs/\${SYSTOOLS_ENV}\"

# Compiler configuration
source \"\${SYSTOOLS_DIR}/activate_systools.sh\"
export LD_LIBRARY_PATH=\"\${SYSTOOLS_DIR}/lib:\${SYSTOOLS_DIR}/x86_64-conda-linux-gnu/sysroot/usr/lib64:\${LD_LIBRARY_PATH}\"
export PKG_CONFIG_PATH=\"\${SYSTOOLS_DIR}/lib/pkgconfig:\${PKG_CONFIG_PATH}\"

# bat
export BAT_THEME=\"Dracula\"

# fzf
# set up fzf key bindings and fuzzy completion
source <(fzf --zsh)

# Direnv
eval \"\$(direnv hook zsh)\"

# Alias
# lsd
alias ll=\"lsd -l\"
alias la=\"lsd -a\"
alias lla=\"lsd -la\"
alias lt=\"lsd --tree\"
alias llsize=\"lsd -l --total-size\"
# fzf
alias preview=\"fzf --preview 'bat --color=always --style=numbers --line-range=:500 {}'\"
"
fi
