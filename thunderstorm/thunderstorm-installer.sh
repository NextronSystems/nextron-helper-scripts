#!/bin/bash
#
# THOR Thunderstorm Installer for THOR 11
# For THOR 10.7, use thor10/thunderstorm-installer.sh
#
# Script parameters
# auto: Do not ask for a confirmation
# uninstall: Remove the Thunderstorm service

VERSION="1.0.0"

# Settings ------------------------------------------------------------
TARGET_DIR="/opt/nextron/thunderstorm"
CONFIG_DIR="/etc/thunderstorm"
CONFIG_FILE="${CONFIG_DIR}/thunderstorm.conf"
STATE_DIR="/var/lib/thunderstorm"
LOG_DIR="/var/log/thunderstorm"
DEFAULT_PORT=8080
SERVICE_USER="thunderstorm"
SERVICE_NAME="thor-thunderstorm"
SERVICE_FILE="/etc/systemd/system/${SERVICE_NAME}.service"
UPDATE_SCRIPT="/usr/local/sbin/thunderstorm-update"
UPDATE_SCRIPT_URL="https://raw.githubusercontent.com/NextronSystems/nextron-helper-scripts/master/thunderstorm/thunderstorm-update.sh"
LOGFILE="./Thunderstorm_Installer_${HOSTNAME}_$(date +%Y%m%d).log"
# useradd is in /usr/sbin. Some sudo configurations do not have this folder in the PATH.
PATH="${PATH}:/sbin:/usr/sbin"

declare -a UPDATE_SERVERS=('update1.nextron-systems.com' 'update2.nextron-systems.com')
# All THOR 11 versions of the TechPreview channel. "%5E" is "^" in URL encoding.
THOR_CHANNEL="techpreview"
THOR_VERSION_CONSTRAINT="%5E11.0.0"

# The service unit starts Thunderstorm with the flags from ${CONFIG_FILE}.
read -r -d '' SERVICE_CONFIG << EOM
[Unit]
Description=THOR Thunderstorm Server
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=${SERVICE_USER}
WorkingDirectory=${TARGET_DIR}
EnvironmentFile=${CONFIG_FILE}
ExecStart=${TARGET_DIR}/tools/thunderstorm --thor-location ${TARGET_DIR} \$THUNDERSTORM_ARGS -- \$THOR_ARGS
# Thunderstorm restarts THOR on SIGHUP to load new signatures. The queue stays.
ExecReload=/bin/kill -HUP \$MAINPID
AmbientCapabilities=CAP_NET_BIND_SERVICE
Restart=always
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
EOM

read -r -d '' THUNDERSTORM_CONFIG << EOM
# Configuration of the THOR Thunderstorm service
# After a change, restart the service: systemctl restart ${SERVICE_NAME}

# Thunderstorm flags. For all flags, enter: ${TARGET_DIR}/tools/thunderstorm --help
# --host 0.0.0.0 lets collectors on other hosts connect.
# To use TLS, add: --cert /path/to/cert.pem --key /path/to/key.pem
THUNDERSTORM_ARGS="--host 0.0.0.0 --port ${DEFAULT_PORT} --upload-dir ${STATE_DIR}/uploads --queue-storage ${STATE_DIR}/queue"

# THOR flags. For all flags, enter: ${TARGET_DIR}/thor-linux-64 --help long
# For example, to send the scan results to a SIEM, add: --remote-log siem.local:514
THOR_ARGS="--text ${LOG_DIR}/thunderstorm.log --json ${LOG_DIR}/thunderstorm.jsonl --log-append --no-html --no-csv"
EOM

# Code ----------------------------------------------------------------

function log {
    printf '%(%F_%T)T %s %s\n' -1 "$1" "$2" >> "${LOGFILE}"
    echo "$2" >&2
}

function check_req {
    for tool in wget unzip md5sum useradd systemctl; do
        if ! command -v "${tool}" > /dev/null; then
            log error "The command '${tool}' is necessary. Install it and start the installer again."
            exit 1
        fi
    done
}

# Writes information about this system to the log file only. It helps Nextron support.
function log_host_info {
    local os kernel ips line
    os=$(sed -n 's/^PRETTY_NAME="\{0,1\}\([^"]*\).*/\1/p' /etc/os-release 2> /dev/null)
    kernel=$(uname -srm)
    ips=$(hostname -I 2> /dev/null)
    for line in "Host: ${HOSTNAME}" "OS: ${os:-unknown}" "Kernel: ${kernel}" "IP addresses: ${ips:-unknown}"; do
        printf '%(%F_%T)T info %s\n' -1 "${line}" >> "${LOGFILE}"
    done
}

# Prints the THOR version installed in ${TARGET_DIR}, or nothing.
function installed_version {
    if [[ -f "${TARGET_DIR}/docs/manifest.yml" ]]; then
        sed -n 's/^version: *"\{0,1\}\([^"]*\).*/\1/p' "${TARGET_DIR}/docs/manifest.yml"
    elif [[ -e "${TARGET_DIR}/thor-linux-64" && ! -e "${TARGET_DIR}/tools/thunderstorm" ]]; then
        # Some THOR 10 packages do not contain a manifest.
        echo 10
    fi
}

# Prints the port from ${CONFIG_FILE}, or ${DEFAULT_PORT}.
function configured_port {
    local port
    port=$(sed -n 's/.*--port[ =]\([0-9]*\).*/\1/p' "${CONFIG_FILE}" 2> /dev/null)
    echo "${port:-${DEFAULT_PORT}}"
}

# Warns if a program other than Thunderstorm listens on the port.
function check_port {
    local port="$1" listeners
    if command -v ss > /dev/null; then
        listeners=$(ss -Hltnp "sport = :${port}")
    elif command -v netstat > /dev/null; then
        listeners=$(netstat -ltnp 2> /dev/null)
        listeners=$(grep -E ":${port}[[:space:]]" <<< "${listeners}")
    else
        log warning "Cannot examine if port ${port} is in use: the commands 'ss' and 'netstat' are not available."
        return
    fi
    if [[ -n "${listeners}" && "${listeners}" != *thunderstorm* ]]; then
        log warning "A different program uses port ${port}. Thunderstorm cannot start on this port:"
        log warning "${listeners}"
        log warning "Stop this program, or change the port in ${CONFIG_FILE} after the installation."
    fi
}

# Warns about an existing installation that the installer changes.
function check_existing_installation {
    local version="$1"
    if [[ -n "${version}" ]]; then
        log warning "THOR ${version} is installed in ${TARGET_DIR}. The installer replaces it with the latest THOR 11 version and keeps ${TARGET_DIR}/config."
    fi
    if [[ -f "${SERVICE_FILE}" ]]; then
        if [[ "$(< "${SERVICE_FILE}")" != "${SERVICE_CONFIG}" ]]; then
            log warning "The installer overwrites ${SERVICE_FILE}. Changes in this file are lost. Put your settings into ${CONFIG_FILE}."
        else
            log info "The service ${SERVICE_NAME} is installed. The installer restarts it."
        fi
    fi
    if [[ -f "${CONFIG_FILE}" ]] && ! grep -q '^THUNDERSTORM_ARGS=' "${CONFIG_FILE}"; then
        log warning "${CONFIG_FILE} does not set THUNDERSTORM_ARGS. Compare it with the default configuration in this script."
    fi
    if [[ -f "${CONFIG_DIR}/thunderstorm.yml" ]]; then
        log warning "THOR 11 does not use ${CONFIG_DIR}/thunderstorm.yml (THOR 10). Move its settings to ${CONFIG_FILE}."
    fi
}

# Warns if a directory does not exist or does not belong to the service user.
function check_dir {
    local owner
    owner=$(stat -c %U "$1" 2> /dev/null)
    if [[ -z "${owner}" ]]; then
        log warning "The directory $1 does not exist."
    elif [[ "${owner}" != "${SERVICE_USER}" ]]; then
        log warning "The directory $1 belongs to '${owner}', not to '${SERVICE_USER}'. Thunderstorm cannot write to it."
    fi
}

function uninstall {
    read -p "Do you really want to remove THOR Thunderstorm with its configuration and queue? (The service user and the log files stay.) (y/N) " -n 1 -r
    echo
    if [[ ! ${REPLY} =~ ^[Yy]$ ]]; then
        log info "Uninstall stopped. No files were removed."
        exit 0
    fi
    systemctl disable --now "${SERVICE_NAME}"
    rm -f "${SERVICE_FILE}" "${UPDATE_SCRIPT}"
    systemctl daemon-reload
    rm -rf "${TARGET_DIR}" "${CONFIG_DIR}" "${STATE_DIR}"
    log info "THOR Thunderstorm is removed. Log files stay in ${LOG_DIR}."
    exit 0
}

# Program -------------------------------------------------------------

echo "=============================================================="
echo "    ________                __            __                "
echo "   /_  __/ /  __ _____  ___/ /__ _______ / /____  ______ _  "
echo "    / / / _ \/ // / _ \/ _  / -_) __(_-</ __/ _ \/ __/  ' \ "
echo "   /_/ /_//_/\_,_/_//_/\_,_/\__/_/ /___/\__/\___/_/ /_/_/_/ "
echo " "
echo "   THOR Thunderstorm Service Installer for THOR 11"
echo "   v${VERSION}"
echo "=============================================================="

if [[ ${EUID} -ne 0 ]]; then
    echo "You must be root to start this script." >&2
    exit 1
fi

log info "Started Thunderstorm Installer - version ${VERSION}"
log info "Writing log file to ${LOGFILE}"
log_host_info

# Check requirements
check_req

# Stop if the target directory contains THOR 10
version=$(installed_version)
major=${version%%.*}
if [[ -n "${major}" && "${major}" -lt 11 ]]; then
    log error "${TARGET_DIR} contains THOR ${major}. This script is for THOR 11 only."
    log error "Do one of these steps:"
    log error "  - To use THOR 10.7, use the THOR 10.7 scripts in the 'thor10' folder:"
    log error "    https://github.com/NextronSystems/nextron-helper-scripts/tree/master/thunderstorm/thor10"
    log error "  - To use THOR 11, remove THOR ${major} with 'thor10/thunderstorm-installer.sh uninstall'."
    log error "    Then start this script again."
    exit 1
fi

if [[ "$1" == "uninstall" ]]; then
    uninstall
fi

# Warn about changes to an existing installation and about port conflicts
port=$(configured_port)
check_existing_installation "${version}"
check_port "${port}"

# Ask for confirmation
if [[ "$1" != "auto" ]]; then
    echo
    echo "The script makes these changes to your system:"
    echo "  1. Install THOR 11 into ${TARGET_DIR}"
    echo "  2. Write a configuration file to ${CONFIG_FILE} (if it does not exist)"
    echo "  3. Add the user '${SERVICE_USER}' for the service"
    echo "  4. Add the service '${SERVICE_NAME}'"
    echo "  5. Install the update script ${UPDATE_SCRIPT}"
    echo
    echo "To remove THOR Thunderstorm, enter: $0 uninstall"
    echo
    read -p "Do you want to install THOR Thunderstorm? (y/N) " -n 1 -r
    echo
    if [[ ! ${REPLY} =~ ^[Yy]$ ]]; then
        log info "Installation stopped."
        exit 0
    fi
fi

# Select the THOR package and the license
arch=$(uname -m)
case "${arch}" in
    x86_64) product="thor-linux"; product_name="THOR 11 for Linux on x86_64" ;;
    aarch64) product="thor-linux-arm"; product_name="THOR 11 for Linux on ARM64" ;;
    *) log error "The architecture ${arch} is not supported."; exit 1 ;;
esac

lic_files=(./*.lic)
if [[ ! -f "${lic_files[0]}" ]]; then
    log error "No license file (*.lic) found in the current folder."
    exit 1
fi
if [[ "${#lic_files[@]}" -gt 1 ]]; then
    log warning "More than one license file found. The installer uses ${lic_files[0]} for the download. Remove the license files that are not valid."
fi
lic_hash=$(md5sum < "${lic_files[0]}")
lic_hash=${lic_hash%% *}

# Add the service user
if ! id "${SERVICE_USER}" > /dev/null 2>&1; then
    log info "Adding user '${SERVICE_USER}' ..."
    useradd --system -M -s /usr/sbin/nologin -c "Thunderstorm Service User" "${SERVICE_USER}"
fi

# Download and extract THOR with the signatures
excl=()
if [[ -f "${TARGET_DIR}/config/thor.yml" ]]; then
    log info "The installer keeps the files in ${TARGET_DIR}/config."
    excl=(-x 'config/*')
fi

install -d "${TARGET_DIR}"
server=${UPDATE_SERVERS[$((RANDOM % ${#UPDATE_SERVERS[@]}))]}
log info "Downloading ${product_name} from ${server} ..."
if ! wget -q -O "${TARGET_DIR}/thor.zip" "https://${server}/api/v2/products/download?product=${product}&channel=${THOR_CHANNEL}&version=${THOR_VERSION_CONSTRAINT}&with=signatures-thor&lic=${lic_hash}"; then
    log error "The download of ${product_name} failed. Make sure that the license is valid and that this system can connect to ${server} (port 443)."
    log error "If you use a proxy, set the variable https_proxy."
    exit 1
fi
if ! unzip -o -q "${TARGET_DIR}/thor.zip" "${excl[@]}" -d "${TARGET_DIR}"; then
    log error "The extraction of ${TARGET_DIR}/thor.zip failed."
    exit 1
fi
rm -f "${TARGET_DIR}/thor.zip"
# thor-util needs the signature revision for the signature updates of Thunderstorm.
if [[ ! -f "${TARGET_DIR}/signatures/sigrev" ]]; then
    log error "The THOR package does not contain the signatures. Thunderstorm cannot detect threats without signatures."
    exit 1
fi

# Thunderstorm updates the signatures with thor-util, which finds the license in the THOR folder.
cp "${lic_files[@]}" "${TARGET_DIR}/"
# Thunderstorm updates THOR files and signatures as the service user.
chown -R "${SERVICE_USER}": "${TARGET_DIR}"

# Write the configuration
if [[ ! -f "${CONFIG_FILE}" ]]; then
    install -d "${CONFIG_DIR}"
    echo "${THUNDERSTORM_CONFIG}" > "${CONFIG_FILE}"
else
    log info "The installer keeps the configuration file ${CONFIG_FILE}."
fi

# Make the directories for the samples and the scan results
service_group=$(id -gn "${SERVICE_USER}")
install -d -o "${SERVICE_USER}" -g "${service_group}" "${STATE_DIR}" "${LOG_DIR}"

# Install the update script
log info "Installing the update script ${UPDATE_SCRIPT} ..."
if wget -q -O "${UPDATE_SCRIPT}" "${UPDATE_SCRIPT_URL}"; then
    chmod +x "${UPDATE_SCRIPT}"
else
    log warning "The download of the update script failed. Get it from ${UPDATE_SCRIPT_URL}."
fi

# Add and start the service
log info "Adding the service ${SERVICE_NAME} ..."
echo "${SERVICE_CONFIG}" > "${SERVICE_FILE}"
systemctl daemon-reload
systemctl enable "${SERVICE_NAME}"
if ! systemctl restart "${SERVICE_NAME}"; then
    log warning "The service ${SERVICE_NAME} did not start. For the error, enter: journalctl -u ${SERVICE_NAME}"
fi

# Check the directories
for dir in "${TARGET_DIR}" "${STATE_DIR}" "${LOG_DIR}"; do
    check_dir "${dir}"
done

echo "=============================================================="
log info "Finished THOR Thunderstorm Service Installer"
echo
echo "Service:          ${SERVICE_NAME} (for example: systemctl status ${SERVICE_NAME})"
echo "Configuration:    ${CONFIG_FILE}"
echo "THOR and license: ${TARGET_DIR}"
echo "Upload and queue: ${STATE_DIR}"
echo "Scan results:     ${LOG_DIR}"
echo "Service log:      journalctl -u ${SERVICE_NAME}"
echo "Update:           thunderstorm-update"
echo "Uninstall:        $0 uninstall"
echo
echo "Thunderstorm loads the signatures before it accepts samples. This can take some minutes."
echo "Then the status page is available on http://${HOSTNAME}:${port}/"
exit 0
