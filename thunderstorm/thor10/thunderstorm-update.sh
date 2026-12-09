#!/bin/bash
#
# THOR Thunderstorm Updater for THOR 10.7
# For THOR 11, use ../thunderstorm-update.sh
# Florian Roth
#
# Script parameters
# full: upgrade the binaries and signatures (default: signatures only)

VERSION="0.2.0"

# Program Directory
PROGRAM_DIR="/opt/nextron/thunderstorm"

# Abort when the installation in the program directory is THOR 11 or newer.
# This script is for THOR 10.7 only.
function abort_if_thor11
{
    local dir="$1"
    local version
    version=$(sed -n 's/^version: *"\{0,1\}\([0-9.]*\).*/\1/p' "$dir/docs/manifest.yml" 2>/dev/null)
    if [[ ! -e "$dir/tools/thunderstorm" ]] && [[ "${version%%.*}" -lt 11 ]]; then
        return 0
    fi
    echo "ERROR: $dir contains THOR ${version:-11 or newer}. This script is for THOR 10.7 only." >&2
    echo "Do one of these steps:" >&2
    echo "  - To use THOR 11, use the THOR 11 scripts:" >&2
    echo "    https://github.com/NextronSystems/nextron-helper-scripts/tree/master/thunderstorm" >&2
    echo "  - To use THOR 10.7, remove THOR 11 with 'thunderstorm-installer.sh uninstall' (THOR 11 script)." >&2
    echo "    Then start this script again." >&2
    exit 1
}

# Program -------------------------------------------------------------

echo "=============================================================="
echo "    ________                __            __                "
echo "   /_  __/ /  __ _____  ___/ /__ _______ / /____  ______ _  "
echo "    / / / _ \/ // / _ \/ _  / -_) __(_-</ __/ _ \/ __/  ' \ "
echo "   /_/ /_//_/\_,_/_//_/\_,_/\__/_/ /___/\__/\___/_/ /_/_/_/ "
echo " "
echo "   THOR Thunderstorm Updater for THOR 10.7"
echo "   v$VERSION"
echo "   Florian Roth, September 2020"
echo "=============================================================="

# Root check
if [ "$(id -u)" != "0" ]; then
   echo "This script must be run as root" 1>&2
   exit 1
fi

abort_if_thor11 "$PROGRAM_DIR"

# Change working directory to THOR default program path
cd $PROGRAM_DIR || { echo "Cannot find THOR Thunderstorm program directory $PROGRAM_DIR. It seems as if Thunderstorm isn't installed."; exit 1; }

# Uninstaller
if [ "$1" == "full" ]; then
    echo "Trying to stop the Thunderstorm service ..."
    systemctl stop thor-thunderstorm || { echo "Cannot stop the Thunderstorm service"; exit 1; }
    echo "Upgrading THOR and signatures ..."
    # Keep THOR 10. The THOR 10.7 package can select the TechPreview channel, which contains THOR 11.
    ./thor-util upgrade --version ^10.0.0 --license-path /etc/thunderstorm
    echo "Restarting Thunderstorm service ..."
    systemctl start thor-thunderstorm || { echo "Cannot start the Thunderstorm service. Check the log /var/log/thunderstorm/thunderstorm.log for errors or try to start it manually in the terminal with /opt/nextron/thunderstorm/thor-linux-64 --thunderstorm -t /etc/thunderstorm/thunderstorm.yml"; exit 1; }
    echo "Successfully updated THOR and signatures"
    exit 0
else
    echo "Updating signatures with thor-util in $PROGRAM_DIR ..."
    ./thor-util update --license-path /etc/thunderstorm
    echo "Successfully updated signatures"
    echo "Now restart the Thunderstorm service at the next opportunity with: sudo systemctl restart thor-thunderstorm"
    echo "Note: Use './thunderstorm-update full' to upgrade the binaries and signatures (warning: it will also restart the service automatically)"
fi
