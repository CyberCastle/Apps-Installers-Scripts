#!/usr/bin/env bash
set -e

# ── Operating system validation ─────────────────────
if [[ "$(uname -s)" != "Linux" ]]; then
    echo "❌ This script can only be run on Linux." >&2
    exit 1
fi

# ── Colors ─────────────────────────────────────────────
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
ok()   { echo -e "${GREEN}✅ $1${NC}"; }
info() { echo -e "${YELLOW}➡️  $1${NC}"; }
err()  { echo -e "${RED}❌ $1${NC}"; exit 1; }

# ── Uninstallation ──────────────────────────────────────
if [[ "${1:-}" == "--uninstall" ]]; then
    echo ""
    echo "╔══════════════════════════════════════════╗"
    echo "║   DBeaver Auto-Updater - Uninstall       ║"
    echo "╚══════════════════════════════════════════╝"
    echo ""

    DESKTOP_LOCAL="$HOME/.local/share/applications/dbeaver-ce.desktop"
    DESKTOP_SYSTEM=""
    for CANDIDATE in \
        /usr/share/applications/dbeaver-ce.desktop \
        /usr/share/applications/dbeaver.desktop \
        /opt/dbeaver/dbeaver-ce.desktop; do
        if [ -f "$CANDIDATE" ]; then
            DESKTOP_SYSTEM="$CANDIDATE"
            break
        fi
    done

    # 1. Remove dbeaver-update script
    if [ -f /usr/local/bin/dbeaver-update ]; then
        info "Removing /usr/local/bin/dbeaver-update..."
        sudo rm -f /usr/local/bin/dbeaver-update
        ok "dbeaver-update script removed."
    else
        info "Script /usr/local/bin/dbeaver-update not found; nothing to remove."
    fi

    # 2. Restore or remove local .desktop file
    if [ -f "$DESKTOP_LOCAL" ]; then
        if [ -n "$DESKTOP_SYSTEM" ]; then
            info "Restoring .desktop from the system file..."
            cp "$DESKTOP_SYSTEM" "$DESKTOP_LOCAL"
            ok "Desktop file restored from $DESKTOP_SYSTEM"
        else
            info "Removing local .desktop file ($DESKTOP_LOCAL)..."
            rm -f "$DESKTOP_LOCAL"
            ok "Local .desktop file removed."
        fi
    else
        info "Local .desktop file not found; nothing to restore."
    fi

    # 3. Uninstall DBeaver with the package manager
    DBEAVER_PKG_INSTALLED=false
    if command -v dpkg &>/dev/null && dpkg-query -W -f='${Status}' dbeaver-ce 2>/dev/null | grep -q "install ok installed"; then
        DBEAVER_PKG_INSTALLED=true
        UNINSTALL_MGR="deb"
    elif command -v rpm &>/dev/null && rpm -q dbeaver-ce &>/dev/null; then
        DBEAVER_PKG_INSTALLED=true
        UNINSTALL_MGR="rpm"
    fi

    if [ "$DBEAVER_PKG_INSTALLED" = true ]; then
        read -r -p "$(echo -e "${YELLOW}[?]${NC} Do you also want to uninstall DBeaver? [y/N] ")" REMOVE_DBEAVER
        if [[ "$REMOVE_DBEAVER" == "y" || "$REMOVE_DBEAVER" == "Y" ]]; then
            info "Uninstalling DBeaver..."
            if [ "$UNINSTALL_MGR" = "deb" ]; then
                sudo apt-get remove -y dbeaver-ce && sudo apt-get autoremove -y 2>/dev/null
            elif [ "$UNINSTALL_MGR" = "rpm" ]; then
                if command -v zypper &>/dev/null; then
                    sudo zypper --non-interactive remove dbeaver-ce
                elif command -v dnf &>/dev/null; then
                    sudo dnf remove -y dbeaver-ce
                else
                    sudo yum remove -y dbeaver-ce
                fi
            fi
            ok "DBeaver uninstalled."
        else
            info "DBeaver was not uninstalled."
        fi
    else
        info "DBeaver is not installed through a package manager."
    fi

    # 4. Update application database
    info "Updating application database..."
    update-desktop-database "$HOME/.local/share/applications/" 2>/dev/null || true
    ok "Database updated."

    echo ""
    echo "╔══════════════════════════════════════════╗"
    echo "║  Uninstallation completed.               ║"
    echo "╚══════════════════════════════════════════╝"
    echo ""
    exit 0
fi

echo ""
echo "╔══════════════════════════════════════════╗"
echo "║     DBeaver Auto-Updater Setup           ║"
echo "╚══════════════════════════════════════════╝"
echo ""

# ── 1. Create the dbeaver-update script ────────────────────
info "Creating /usr/local/bin/dbeaver-update script..."

sudo tee /usr/local/bin/dbeaver-update > /dev/null << 'SCRIPT'
#!/usr/bin/env bash
set -e
set -o pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info()    { echo -e "${GREEN}[INFO]${NC} $1"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }

GITHUB_API="https://api.github.com/repos/dbeaver/dbeaver/releases/latest"

# ── Detect package manager ──────────────────────────
if command -v dpkg &>/dev/null && command -v apt-get &>/dev/null; then
    PKG_MGR="deb"
elif command -v rpm &>/dev/null && (command -v zypper &>/dev/null || command -v dnf &>/dev/null || command -v yum &>/dev/null); then
    PKG_MGR="rpm"
else
    PKG_MGR="unknown"
fi

echo ""
echo "╔══════════════════════════════════════════╗"
echo "║            Update checker                ║"
echo "╚══════════════════════════════════════════╝"
echo ""

log_info "Checking installed DBeaver version..."
INSTALLED=""
if [ "$PKG_MGR" = "deb" ]; then
    if dpkg-query -W -f='${Status}' dbeaver-ce 2>/dev/null | grep -q "install ok installed"; then
        INSTALLED=$(dpkg-query --showformat='${Version}' --show dbeaver-ce 2>/dev/null)
        log_info "Installed version: $INSTALLED"
    else
        log_warning "DBeaver is not installed through .deb"
    fi
elif [ "$PKG_MGR" = "rpm" ]; then
    if rpm -q dbeaver-ce &>/dev/null; then
        INSTALLED=$(rpm -q --queryformat '%{VERSION}' dbeaver-ce 2>/dev/null)
        log_info "Installed version: $INSTALLED"
    else
        log_warning "DBeaver is not installed through .rpm"
    fi
else
    log_warning "Unsupported package manager. Cannot check the installed version."
fi

log_info "Checking latest version available on GitHub..."
API_RESPONSE=$(curl -fsSL "$GITHUB_API")
REMOTE_VERSION=$(echo "$API_RESPONSE" | grep '"tag_name"' | head -1 | grep -oP '"tag_name":\s*"\K[^"]+' )

if [ -z "$REMOTE_VERSION" ]; then
    log_error "Could not get the latest version. Check your internet connection."
    log_warning "Starting DBeaver without updating..."
    notify-send "DBeaver" "⚠️ Could not check for updates" --icon=dbeaver 2>/dev/null || true
    exec dbeaver-ce
fi

log_info "Latest available version: $REMOTE_VERSION"
REMOTE_CLEAN="${REMOTE_VERSION#v}"

if [ -n "$INSTALLED" ] && [ "$INSTALLED" = "$REMOTE_CLEAN" ]; then
    log_info "DBeaver is already up to date ($INSTALLED). Starting..."
    notify-send "DBeaver" "✅ Already up to date ($INSTALLED)" --icon=dbeaver 2>/dev/null || true
    exec dbeaver-ce
fi

echo ""
if [ -n "$INSTALLED" ]; then
    log_warning "New version available: $REMOTE_CLEAN (installed: $INSTALLED)"
else
    log_warning "DBeaver $REMOTE_CLEAN is available."
fi

read -r -p "$(echo -e "${BLUE}[?]${NC} Do you want to update now? [Y/n] ")" UPDATE_ANSWER

if [[ "$UPDATE_ANSWER" == "n" || "$UPDATE_ANSWER" == "N" ]]; then
    log_info "Update postponed. Starting DBeaver..."
    exec dbeaver-ce
fi

if [ "$PKG_MGR" = "rpm" ]; then
    PKG_EXT="rpm"
    log_info "Getting .rpm download URL..."
    PKG_URL=$(echo "$API_RESPONSE" \
        | grep '"browser_download_url"' \
        | grep -i '\.rpm' \
        | grep -i 'x86_64\|amd64' \
        | head -1 \
        | grep -oP '"browser_download_url":\s*"\K[^"]+' )
    if [ -z "$PKG_URL" ]; then
        log_warning "Asset not found through API; using direct URL..."
        PKG_URL="https://github.com/dbeaver/dbeaver/releases/download/${REMOTE_VERSION}/dbeaver-ce-${REMOTE_CLEAN}-stable.x86_64.rpm"
    fi
else
    PKG_EXT="deb"
    log_info "Getting .deb download URL..."
    PKG_URL=$(echo "$API_RESPONSE" \
        | grep '"browser_download_url"' \
        | grep -i '\.deb' \
        | grep -i 'amd64\|x86_64' \
        | head -1 \
        | grep -oP '"browser_download_url":\s*"\K[^"]+' )
    if [ -z "$PKG_URL" ]; then
        log_warning "Asset not found through API; using direct URL..."
        PKG_URL="https://github.com/dbeaver/dbeaver/releases/download/${REMOTE_VERSION}/dbeaver-ce_${REMOTE_CLEAN}_amd64.deb"
    fi
fi

log_info "URL: $PKG_URL"

log_info "Downloading DBeaver $REMOTE_CLEAN..."
TMP_DIR=$(mktemp -d)
PKG_FILE="$TMP_DIR/dbeaver.$PKG_EXT"
if curl -L --progress-bar "$PKG_URL" -o "$PKG_FILE"; then
    log_info "Download completed."
else
    log_error "Download failed. Starting DBeaver with the current version..."
    rm -rf "$TMP_DIR"
    notify-send "DBeaver" "❌ Update download failed" --icon=dbeaver 2>/dev/null || true
    exec dbeaver-ce
fi

log_info "Installing DBeaver $REMOTE_CLEAN..."
if [ "$PKG_MGR" = "rpm" ]; then
    if command -v zypper &>/dev/null; then
        INSTALL_OK=false
        sudo zypper --non-interactive --no-gpg-checks install --allow-unsigned-rpm "$PKG_FILE" && INSTALL_OK=true
    elif command -v dnf &>/dev/null; then
        INSTALL_OK=false
        sudo dnf install -y "$PKG_FILE" && INSTALL_OK=true
    else
        INSTALL_OK=false
        sudo yum localinstall -y "$PKG_FILE" && INSTALL_OK=true
    fi
else
    INSTALL_OK=false
    sudo dpkg -i "$PKG_FILE" && sudo apt-get install -f -y 2>/dev/null && INSTALL_OK=true
fi

if [ "$INSTALL_OK" = true ]; then
    log_info "Update completed successfully!"
    notify-send "DBeaver" "🎉 Updated to $REMOTE_CLEAN!" --icon=dbeaver 2>/dev/null || true
else
    log_error "Installation failed. Starting DBeaver with the current version..."
    notify-send "DBeaver" "❌ Update installation failed" --icon=dbeaver 2>/dev/null || true
fi

rm -rf "$TMP_DIR"

log_info "Starting DBeaver..."
exec dbeaver-ce
SCRIPT

ok "dbeaver-update script created."

# ── 2. Make executable ──────────────────────────────────
info "Setting executable permissions..."
sudo chmod +x /usr/local/bin/dbeaver-update
ok "Permissions set."

# ── 3. Check whether DBeaver is installed ───────────────
# Detect package manager
if command -v dpkg &>/dev/null && command -v apt-get &>/dev/null; then
    HOST_PKG_MGR="deb"
elif command -v rpm &>/dev/null && (command -v zypper &>/dev/null || command -v dnf &>/dev/null || command -v yum &>/dev/null); then
    HOST_PKG_MGR="rpm"
else
    HOST_PKG_MGR="unknown"
fi

DBEAVER_INSTALLED=false
if [ "$HOST_PKG_MGR" = "deb" ]; then
    dpkg-query -W -f='${Status}' dbeaver-ce 2>/dev/null | grep -q "install ok installed" && DBEAVER_INSTALLED=true
elif [ "$HOST_PKG_MGR" = "rpm" ]; then
    rpm -q dbeaver-ce &>/dev/null && DBEAVER_INSTALLED=true
fi

if [ "$DBEAVER_INSTALLED" = false ]; then
    info "DBeaver is not installed. Proceeding with installation..."

    GITHUB_API="https://api.github.com/repos/dbeaver/dbeaver/releases/latest"
    info "Checking latest version on GitHub..."
    API_RESPONSE=$(curl -fsSL "$GITHUB_API") || err "Could not connect to GitHub. Check your internet connection."
    REMOTE_VERSION=$(echo "$API_RESPONSE" | grep '"tag_name"' | head -1 | grep -oP '"tag_name":\s*"\K[^"]+')
    [ -z "$REMOTE_VERSION" ] && err "Could not get the DBeaver version."
    REMOTE_CLEAN="${REMOTE_VERSION#v}"
    info "Version to install: $REMOTE_CLEAN"

    TMP_DIR=$(mktemp -d)
    if [ "$HOST_PKG_MGR" = "rpm" ]; then
        PKG_EXT="rpm"
        PKG_URL=$(echo "$API_RESPONSE" \
            | grep '"browser_download_url"' \
            | grep -i '\.rpm' \
            | grep -i 'x86_64\|amd64' \
            | head -1 \
            | grep -oP '"browser_download_url":\s*"\K[^"]+')
        [ -z "$PKG_URL" ] && PKG_URL="https://github.com/dbeaver/dbeaver/releases/download/${REMOTE_VERSION}/dbeaver-ce-${REMOTE_CLEAN}-stable.x86_64.rpm"
    elif [ "$HOST_PKG_MGR" = "deb" ]; then
        PKG_EXT="deb"
        PKG_URL=$(echo "$API_RESPONSE" \
            | grep '"browser_download_url"' \
            | grep -i '\.deb' \
            | grep -i 'amd64\|x86_64' \
            | head -1 \
            | grep -oP '"browser_download_url":\s*"\K[^"]+')
        [ -z "$PKG_URL" ] && PKG_URL="https://github.com/dbeaver/dbeaver/releases/download/${REMOTE_VERSION}/dbeaver-ce_${REMOTE_CLEAN}_amd64.deb"
    else
        rm -rf "$TMP_DIR"
        err "Unsupported package manager. Install DBeaver manually."
    fi

    info "Downloading DBeaver $REMOTE_CLEAN..."
    PKG_FILE="$TMP_DIR/dbeaver.$PKG_EXT"
    curl -L --progress-bar "$PKG_URL" -o "$PKG_FILE" || { rm -rf "$TMP_DIR"; err "Download failed."; }

    info "Installing DBeaver $REMOTE_CLEAN..."
    if [ "$HOST_PKG_MGR" = "rpm" ]; then
        if command -v zypper &>/dev/null; then
            sudo zypper --non-interactive --no-gpg-checks install --allow-unsigned-rpm "$PKG_FILE" || { rm -rf "$TMP_DIR"; err "Installation failed."; }
        elif command -v dnf &>/dev/null; then
            sudo dnf install -y "$PKG_FILE" || { rm -rf "$TMP_DIR"; err "Installation failed."; }
        else
            sudo yum localinstall -y "$PKG_FILE" || { rm -rf "$TMP_DIR"; err "Installation failed."; }
        fi
    else
        sudo dpkg -i "$PKG_FILE" || true
        sudo apt-get install -f -y || { rm -rf "$TMP_DIR"; err "Installation failed."; }
    fi
    rm -rf "$TMP_DIR"
    ok "DBeaver $REMOTE_CLEAN installed successfully."
fi

# ── 4. Find the DBeaver .desktop file ─────────────
DESKTOP_LOCAL="$HOME/.local/share/applications/dbeaver-ce.desktop"
DESKTOP_SYSTEM=""

for CANDIDATE in \
    /usr/share/applications/dbeaver-ce.desktop \
    /usr/share/applications/dbeaver.desktop \
    /opt/dbeaver/dbeaver-ce.desktop; do
    if [ -f "$CANDIDATE" ]; then
        DESKTOP_SYSTEM="$CANDIDATE"
        break
    fi
done

if [ ! -f "$DESKTOP_LOCAL" ]; then
    info "Copying system .desktop file to local applications..."
    if [ -n "$DESKTOP_SYSTEM" ]; then
        mkdir -p "$HOME/.local/share/applications"
        cp "$DESKTOP_SYSTEM" "$DESKTOP_LOCAL"
        ok "Copied from $DESKTOP_SYSTEM"
    else
        err "DBeaver .desktop file not found after installation!"
    fi
else
    ok "Local .desktop file already present."
fi

# ── 5. Modify Exec= and icon ─────────────────────────────────
set_desktop_entry_key() {
    local key="$1"
    local value="$2"
    local file="$3"
    local tmp_file
    tmp_file="$(mktemp)"

    awk -v key="$key" -v value="$value" '
        BEGIN { in_main=0; done=0 }
        $0 == "[Desktop Entry]" { in_main=1; print; next }
        in_main && /^\[/ {
            if (!done) { print key "=" value; done=1 }
            in_main=0
        }
        in_main && index($0, key "=") == 1 {
            if (!done) { print key "=" value; done=1 }
            next
        }
        { print }
        END {
            if (in_main && !done) { print key "=" value }
        }
    ' "$file" > "$tmp_file"

    mv "$tmp_file" "$file"
}

info "Modifying Exec= line in the .desktop file..."
# Force XWayland for Eclipse/SWT window matching on KDE/KWin Wayland.
# KWin can then use StartupWMClass to associate the running window with this launcher icon.
set_desktop_entry_key "Exec" 'env GDK_BACKEND=x11 bash -c "dbeaver-update"' "$DESKTOP_LOCAL"
ok "Exec= line updated."

info "Adjusting .desktop icon for KWin/Wayland..."
ICON_PATH=""

# Prefer the absolute icon declared by the system .desktop file, if it exists.
if [ -n "$DESKTOP_SYSTEM" ]; then
    SYSTEM_ICON=$(grep -m1 '^Icon=' "$DESKTOP_SYSTEM" 2>/dev/null | cut -d= -f2- || true)
    if [ -n "$SYSTEM_ICON" ] && [ -f "$SYSTEM_ICON" ]; then
        ICON_PATH="$SYSTEM_ICON"
    fi
fi

# If the local .desktop file already had a valid absolute icon, keep it.
if [ -z "$ICON_PATH" ]; then
    LOCAL_ICON=$(grep -m1 '^Icon=' "$DESKTOP_LOCAL" 2>/dev/null | cut -d= -f2- || true)
    if [ -n "$LOCAL_ICON" ] && [ -f "$LOCAL_ICON" ]; then
        ICON_PATH="$LOCAL_ICON"
    fi
fi

# Common paths for .deb/.rpm packages and installations under /opt.
if [ -z "$ICON_PATH" ]; then
    for CANDIDATE in \
        /usr/share/dbeaver/icon.xpm \
        /usr/share/dbeaver/dbeaver.png \
        /usr/share/dbeaver/dbeaver-ce.png \
        /opt/dbeaver/icon.xpm \
        /opt/dbeaver/dbeaver.png \
        /opt/dbeaver/dbeaver-ce.png; do
        if [ -f "$CANDIDATE" ]; then
            ICON_PATH="$CANDIDATE"
            break
        fi
    done
fi

# Last resort: icon theme name.
[ -n "$ICON_PATH" ] || ICON_PATH="dbeaver"

set_desktop_entry_key "Icon" "$ICON_PATH" "$DESKTOP_LOCAL"
set_desktop_entry_key "StartupWMClass" "DBeaver" "$DESKTOP_LOCAL"
set_desktop_entry_key "StartupNotify" "true" "$DESKTOP_LOCAL"

ok "Icon and StartupWMClass updated."

# ── 6. Update launcher database ────────────
info "Updating application database..."
update-desktop-database "$HOME/.local/share/applications/" 2>/dev/null || true
ok "Database updated."

# ── End ──────────────────────────────────────────────────
echo ""
echo "╔══════════════════════════════════════════╗"
echo "║  Setup completed successfully!           ║"
echo "║                                          ║"
echo "║  From now on, when opening DBeaver       ║"
echo "║  from the applications menu, you will    ║"
echo "║  be asked whether you want to update     ║"
echo "║  whenever a new version is available.    ║"
echo "╚══════════════════════════════════════════╝"
echo ""
