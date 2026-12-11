#!/bin/bash
#
# THOR Thunderstorm Updater for THOR 11
# For THOR 10.7, use thor10/thunderstorm-update.sh
#
# Script parameters
# full: Upgrade THOR and the signatures (default: signatures only)

VERSION="1.0.0"

PROGRAM_DIR="/opt/nextron/thunderstorm"
SERVICE_USER="thunderstorm"
SERVICE_NAME="thor-thunderstorm"

echo "=============================================================="
echo "    ________                __            __                "
echo "   /_  __/ /  __ _____  ___/ /__ _______ / /____  ______ _  "
echo "    / / / _ \/ // / _ \/ _  / -_) __(_-</ __/ _ \/ __/  ' \ "
echo "   /_/ /_//_/\_,_/_//_/\_,_/\__/_/ /___/\__/\___/_/ /_/_/_/ "
echo " "
echo "   THOR Thunderstorm Updater for THOR 11"
echo "   v${VERSION}"
echo "=============================================================="

if [[ ${EUID} -ne 0 ]]; then
    echo "You must be root to start this script." >&2
    exit 1
fi

cd "${PROGRAM_DIR}" || { echo "The folder ${PROGRAM_DIR} does not exist. Thunderstorm is not installed." >&2; exit 1; }

major=$(sed -n 's/^version: *"\{0,1\}\([0-9]*\).*/\1/p' docs/manifest.yml 2>/dev/null)
if [[ ! -e tools/thunderstorm || "${major:-0}" -lt 11 ]]; then
    echo "ERROR: ${PROGRAM_DIR} does not contain THOR 11. This script is for THOR 11 only." >&2
    echo "For THOR 10.7, use the THOR 10.7 scripts in the 'thor10' folder:" >&2
    echo "  https://github.com/NextronSystems/nextron-helper-scripts/tree/master/thunderstorm/thor10" >&2
    exit 1
fi

if [[ "$1" == "full" ]]; then
    # Thunderstorm keeps the queue on the disk when it stops.
    echo "Stopping the Thunderstorm service ..."
    systemctl stop "${SERVICE_NAME}" || { echo "Cannot stop the Thunderstorm service." >&2; exit 1; }
    echo "Upgrading THOR and the signatures ..."
    # Keep THOR 11. The TechPreview channel can contain a newer major version.
    ./thor-util upgrade --version '^11.0.0-0'
    result=$?
    chown -R "${SERVICE_USER}": "${PROGRAM_DIR}"
    echo "Starting the Thunderstorm service ..."
    systemctl start "${SERVICE_NAME}" || { echo "Cannot start the Thunderstorm service. For the error, enter: journalctl -u ${SERVICE_NAME}" >&2; exit 1; }
    [[ "${result}" -eq 0 ]] || { echo "The upgrade failed." >&2; exit 1; }
    echo "THOR and the signatures are up to date."
else
    echo "Updating the signatures ..."
    ./thor-util update
    result=$?
    chown -R "${SERVICE_USER}": "${PROGRAM_DIR}"
    [[ "${result}" -eq 0 ]] || { echo "The update failed." >&2; exit 1; }
    # Thunderstorm restarts THOR to load the new signatures. The queue stays.
    systemctl reload "${SERVICE_NAME}" || { echo "Cannot reload the Thunderstorm service." >&2; exit 1; }
    echo "The signatures are up to date."
    echo "To upgrade THOR and the signatures, enter: thunderstorm-update full"
fi
