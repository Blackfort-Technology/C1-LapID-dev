#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_NAME="Blackfort Agent Installer"
PKG_URL="https://packages.wazuh.com/4.x/apt/pool/main/w/wazuh-agent/wazuh-agent_4.14.3-1_amd64.deb"
PKG_FILE="/tmp/blackfort-agent-c1-dev.deb"

WAZUH_MANAGER="c1-lapid-dev.blackfort-tec.de"
WAZUH_AGENT_GROUP="LapID"
WAZUH_AGENT_NAME="${WAZUH_AGENT_NAME:-$(hostname -f 2>/dev/null || hostname)}"

cleanup() {
    rm -f "$PKG_FILE"
}
trap cleanup EXIT

error() {
    echo "[ERROR] $1" >&2
    exit 1
}

info() {
    echo "[INFO] $1"
}

require_root() {
    if [[ "${EUID}" -ne 0 ]]; then
        error "Bitte mit Root-Rechten ausführen, z. B. mit: curl -fsSL <RAW-URL> | sudo bash"
    fi
}

detect_arch() {
    local arch
    arch="$(dpkg --print-architecture 2>/dev/null || true)"

    case "$arch" in
        amd64)
            info "Architektur erkannt: amd64"
            ;;
        *)
            error "Nicht unterstützte Architektur: ${arch:-unbekannt}. Dieses Installationsskript unterstützt aktuell nur amd64."
            ;;
    esac
}

check_dependencies() {
    if ! command -v dpkg >/dev/null 2>&1; then
        error "dpkg wurde nicht gefunden. Dieses Skript ist für Debian/Ubuntu-Systeme gedacht."
    fi

    if ! command -v systemctl >/dev/null 2>&1; then
        error "systemctl wurde nicht gefunden. Das Zielsystem scheint kein systemd zu verwenden."
    fi

    if command -v curl >/dev/null 2>&1; then
        DOWNLOADER="curl"
    elif command -v wget >/dev/null 2>&1; then
        DOWNLOADER="wget"
    else
        error "Weder curl noch wget gefunden. Bitte eines der Tools installieren."
    fi
}

download_package() {
    info "Lade Blackfort Agent Paket herunter ..."

    if [[ "$DOWNLOADER" == "curl" ]]; then
        curl -fLso "$PKG_FILE" "$PKG_URL" || error "Download fehlgeschlagen."
    else
        wget -qO "$PKG_FILE" "$PKG_URL" || error "Download fehlgeschlagen."
    fi

    [[ -s "$PKG_FILE" ]] || error "Heruntergeladene Paketdatei ist leer oder fehlt."
}

check_existing_installation() {
    if dpkg -s wazuh-agent >/dev/null 2>&1; then
        info "wazuh-agent ist bereits installiert."

        if systemctl is-enabled wazuh-agent >/dev/null 2>&1; then
            info "Dienst wazuh-agent ist bereits aktiviert."
        fi

        info "Installation wird dennoch erneut ausgeführt, um Konfigurationswerte zu setzen oder zu aktualisieren."
    fi
}

install_package() {
    info "Installiere Blackfort Agent ..."

    WAZUH_MANAGER="$WAZUH_MANAGER" \
    WAZUH_AGENT_GROUP="$WAZUH_AGENT_GROUP" \
    WAZUH_AGENT_NAME="$WAZUH_AGENT_NAME" \
    dpkg -i "$PKG_FILE" || error "Paketinstallation fehlgeschlagen."
}

enable_and_start_service() {
    info "Aktiviere und starte wazuh-agent ..."

    systemctl daemon-reload || true
    systemctl enable wazuh-agent >/dev/null 2>&1 || error "Dienst konnte nicht aktiviert werden."
    systemctl restart wazuh-agent || error "Dienst konnte nicht gestartet werden."
}

show_status() {
    info "Installation abgeschlossen."
    echo
    echo "Blackfort Agent wurde installiert."
    echo "Manager:     $WAZUH_MANAGER"
    echo "Gruppe:      $WAZUH_AGENT_GROUP"
    echo "Agent-Name:  $WAZUH_AGENT_NAME"
    echo
    echo "Dienststatus:"
    systemctl --no-pager --full status wazuh-agent || true
}

main() {
    info "$SCRIPT_NAME gestartet"
    require_root
    detect_arch
    check_dependencies
    check_existing_installation
    download_package
    install_package
    enable_and_start_service
    show_status
}

main "$@"
