#!/bin/bash
set -e

get_os_type() {

    # Determine the operating system and architecture
    local OS_NAME ARCH_NAME
    OS_NAME=$(uname -s)
    ARCH_NAME=$(uname -m)

    OS_TYPE=""
    # Check for ARM-based macOS
    if [ "$OS_NAME" = "Darwin" ] && [ "$ARCH_NAME" = "arm64" ]; then
        OS_TYPE="macos"
    # Check for RHEL 8 x86
    elif [ "$OS_NAME" = "Linux" ] && [ -f /etc/redhat-release ] && \
        [ "$ARCH_NAME" = "x86_64" ] && grep -q "release 8" /etc/redhat-release; then
        OS_TYPE="rhel8"
    else
        >&2 echo "Unsupported OS or architecture."
        exit 1
    fi
    export OS_TYPE

}

# Expand home directories and variable references without splitting the path.
resolve_install_root() {
    local path="$1" home_part name result=""
    local home_pattern='^~[a-zA-Z0-9_.-]*$'
    local var_pattern='\$\{([a-zA-Z_][a-zA-Z0-9_]*)\}|\$([a-zA-Z_][a-zA-Z0-9_]*)'

    home_part=${path%%/*}
    if [[ "$home_part" =~ $home_pattern ]]; then
        # Only the validated ~ or ~user component needs shell expansion.
        eval "result=$home_part"
        path=${path#"$home_part"}
    fi
    while [[ "$path" =~ $var_pattern ]]; do
        name=${BASH_REMATCH[1]:-${BASH_REMATCH[2]}}
        if [ -z "${!name}" ]; then
            >&2 echo "ERROR: \$${name} in '$1' is not set or is empty. Export it or use another path."
            return 1
        fi
        result+="${path%%"${BASH_REMATCH[0]}"*}${!name}"
        path=${path#*"${BASH_REMATCH[0]}"}
    done
    printf '%s\n' "$result$path"
}

get_install_root_prefix() {

    # root directory to install everything
    if [ -z "${INSTALL_ROOT_PREFIX}" ]; then
        echo "INSTALL_ROOT_PREFIX is not set or is empty. Defaulting to \${HOME}/Softwares."
        export INSTALL_ROOT_PREFIX='${HOME}/Softwares'
    fi
    # Keep the original prefix for generated shell configuration.
    # shellcheck disable=SC2034  # used by the scripts that source this file
    INSTALL_ROOT=$(resolve_install_root "$INSTALL_ROOT_PREFIX") || exit 1

}

get_script_root_prefix() {

    # root directory of workspace setup scripts
    SCRIPT_ROOT_PREFIX=$(realpath -- "${BASH_SOURCE[0]}")
    SCRIPT_ROOT_PREFIX=$(dirname -- "$(dirname -- "$SCRIPT_ROOT_PREFIX")")
    export SCRIPT_ROOT_PREFIX

}

# Initialize environment
init_setup() {
    get_os_type
    get_install_root_prefix
    get_script_root_prefix
}
