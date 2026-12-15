#!/bin/bash

if [ -z "${SYSTOOLS_DIR}" ]; then
    echo "SYSTOOLS_DIR is not set." >&2
    return 1
fi

# Switch CONDA_PREFIX
CONDA_PREFIX_OLD=${CONDA_PREFIX}
CONDA_PREFIX=${SYSTOOLS_DIR}

# Execute scripts inside deactivate.d folder
for FILE in "${SYSTOOLS_DIR}"/etc/conda/deactivate.d/*.sh; do
    [ -f "${FILE}" ] && source "${FILE}"
done

# Switch back CONDA_PREFIX
CONDA_PREFIX=${CONDA_PREFIX_OLD}
unset CONDA_PREFIX_OLD FILE
