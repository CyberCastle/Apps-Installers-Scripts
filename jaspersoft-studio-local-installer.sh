#!/usr/bin/env bash
set -Eeuo pipefail

# Local installer/updater for Jaspersoft Studio / JasperReports Studio.
# It does not download anything and does not install update scripts in the PATH.
#
# Usage:
#   ./jaspersoft-studio-local-installer.sh --file /path/js-studiocomm_7.0.6_linux_x86_64.tgz
#   ./jaspersoft-studio-local-installer.sh --install-dir "$HOME/.local/opt/jaspersoft-studio" --file /path/file.tar.gz
#   ./jaspersoft-studio-local-installer.sh --uninstall

APP_NAME="Jaspersoft Studio"
DESKTOP_ID="jaspersoft-studio.desktop"
DEFAULT_INSTALL_DIR="/opt/jaspersoft-studio"

INSTALL_DIR="$DEFAULT_INSTALL_DIR"
INSTALLER_FILE=""
DESKTOP_SCOPE="user"
RUN_AFTER_INSTALL="false"
FORCE_XWAYLAND="true"
UNINSTALL="false"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

# Logs go to stderr to avoid contaminating variables captured with $(...).
ok()   { printf "%b\n" "${GREEN}✅ $*${NC}" >&2; }
info() { printf "%b\n" "${YELLOW}➡  $*${NC}" >&2; }
warn() { printf "%b\n" "${BLUE}⚠  $*${NC}" >&2; }
err()  { printf "%b\n" "${RED}❌ $*${NC}" >&2; exit 1; }

usage() {
  cat <<USAGE
Usage: $0 [options]

Options:
  --file PATH             Path to the .tar.gz/.tgz manually downloaded from Jaspersoft.
  --install-dir PATH      Installation directory. Default: $DEFAULT_INSTALL_DIR
  --desktop-scope user    Create the launcher only for the current user. Default.
  --desktop-scope system  Create the launcher in /usr/share/applications.
  --no-xwayland           Do not force GDK_BACKEND=x11 in the launcher.
  --run                   Run Jaspersoft Studio when finished.
  --uninstall             Remove the installation and launcher created by this script.
  -h, --help              Show this help.

Example:
  $0 --file "$HOME/Downloads/js-studiocomm_7.0.6_linux_x86_64.tgz"
USAGE
}

need_linux() {
  [[ "$(uname -s)" == "Linux" ]] || err "This script can only be run on Linux."
}

have_cmd() {
  command -v "$1" >/dev/null 2>&1
}

run_as_needed_for_path() {
  local target="$1"
  shift

  # To create/modify an existing file, permissions on the file are enough.
  # To create/delete/rename a directory entry, permissions on the parent directory
  # are required. We use the parent directory as the general criterion because it is
  # safer for rm -rf, mkdir, cp to new paths, mv, etc.
  local check_path
  check_path="$(dirname "$target")"

  if [[ -w "$check_path" ]]; then
    "$@"
  else
    have_cmd sudo || err "sudo is required to write to $target."
    sudo "$@"
  fi
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --file)
        [[ $# -ge 2 ]] || err "Missing path after --file."
        INSTALLER_FILE="$2"
        shift 2
        ;;
      --file=*)
        INSTALLER_FILE="${1#*=}"
        shift
        ;;
      --install-dir)
        [[ $# -ge 2 ]] || err "Missing path after --install-dir."
        INSTALL_DIR="$2"
        shift 2
        ;;
      --install-dir=*)
        INSTALL_DIR="${1#*=}"
        shift
        ;;
      --desktop-scope)
        [[ $# -ge 2 ]] || err "Missing user/system after --desktop-scope."
        DESKTOP_SCOPE="$2"
        shift 2
        ;;
      --desktop-scope=*)
        DESKTOP_SCOPE="${1#*=}"
        shift
        ;;
      --no-xwayland)
        FORCE_XWAYLAND="false"
        shift
        ;;
      --run)
        RUN_AFTER_INSTALL="true"
        shift
        ;;
      --uninstall)
        UNINSTALL="true"
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        err "Unrecognized option: $1"
        ;;
    esac
  done

  [[ "$DESKTOP_SCOPE" == "user" || "$DESKTOP_SCOPE" == "system" ]] || err "--desktop-scope must be user or system."
}

abs_path() {
  local path="$1"
  if [[ "$path" == /* ]]; then
    printf '%s\n' "$path"
  else
    printf '%s/%s\n' "$(pwd)" "$path"
  fi
}

ask_file_if_needed() {
  if [[ -z "$INSTALLER_FILE" ]]; then
    printf "%b" "${BLUE}[?]${NC} Path to the Jaspersoft Studio .tar.gz/.tgz installer: " >&2
    read -r INSTALLER_FILE
  fi

  [[ -n "$INSTALLER_FILE" ]] || err "No installation file was specified."
  INSTALLER_FILE="$(abs_path "$INSTALLER_FILE")"
  [[ -f "$INSTALLER_FILE" ]] || err "File does not exist: $INSTALLER_FILE"

  case "$INSTALLER_FILE" in
    *.tar.gz|*.tgz) ;;
    *) err "The file must be .tar.gz or .tgz: $INSTALLER_FILE" ;;
  esac
}

desktop_path() {
  if [[ "$DESKTOP_SCOPE" == "system" ]]; then
    printf '%s\n' "/usr/share/applications/$DESKTOP_ID"
  else
    printf '%s\n' "$HOME/.local/share/applications/$DESKTOP_ID"
  fi
}

remove_path_if_exists() {
  local path="$1"
  if [[ -e "$path" || -L "$path" ]]; then
    run_as_needed_for_path "$path" rm -rf "$path"
  fi
}

uninstall_app() {
  info "Removing launchers..."
  remove_path_if_exists "$HOME/.local/share/applications/$DESKTOP_ID"
  remove_path_if_exists "/usr/share/applications/$DESKTOP_ID"

  info "Removing installation: $INSTALL_DIR"
  remove_path_if_exists "$INSTALL_DIR"

  update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true

  ok "Uninstallation completed."
}

extract_installer() {
  local tmp_dir="$1"
  local exe=""

  info "Extracting $INSTALLER_FILE..."
  tar -xzf "$INSTALLER_FILE" -C "$tmp_dir"

  exe="$(find "$tmp_dir" -type f -name "$APP_NAME" -perm /111 | head -n 1 || true)"

  if [[ -z "$exe" ]]; then
    exe="$(find "$tmp_dir" -type f -name "$APP_NAME" | head -n 1 || true)"
  fi

  [[ -n "$exe" ]] || err "Executable '$APP_NAME' was not found inside the archive."

  dirname "$exe"
}

copy_installation() {
  local src_dir="$1"
  local parent
  parent="$(dirname "$INSTALL_DIR")"

  [[ -d "$src_dir" ]] || err "Invalid extracted directory: $src_dir"
  [[ -f "$src_dir/$APP_NAME" ]] || err "Executable not found at: $src_dir/$APP_NAME"

  info "Installing to $INSTALL_DIR..."
  run_as_needed_for_path "$parent" mkdir -p "$parent"

  if [[ -e "$INSTALL_DIR" || -L "$INSTALL_DIR" ]]; then
    warn "An installation already exists. It will be replaced directly without a backup: $INSTALL_DIR"
    run_as_needed_for_path "$INSTALL_DIR" rm -rf "$INSTALL_DIR"
  fi

  run_as_needed_for_path "$INSTALL_DIR" mkdir -p "$INSTALL_DIR"
  run_as_needed_for_path "$INSTALL_DIR" cp -a "$src_dir"/. "$INSTALL_DIR"/
  run_as_needed_for_path "$INSTALL_DIR/$APP_NAME" chmod +x "$INSTALL_DIR/$APP_NAME"

  ok "Files installed."
}

ensure_ini_parameters() {
  local ini="$INSTALL_DIR/$APP_NAME.ini"

  if [[ ! -f "$ini" ]]; then
    warn "$ini was not found; skipping .ini adjustment."
    return 0
  fi

  info "Adjusting runtime parameters in $ini..."

  local tmp_ini
  tmp_ini="$(mktemp)"
  cp "$ini" "$tmp_ini"

  if ! grep -qx -- '-name' "$tmp_ini"; then
    sed -i '1i-name\nJaspersoft Studio' "$tmp_ini"
  fi

  if ! grep -qx -- '--launcher.GTK_version' "$tmp_ini"; then
    sed -i '1i--launcher.GTK_version\n3' "$tmp_ini"
  fi

  run_as_needed_for_path "$ini" cp "$tmp_ini" "$ini"
  rm -f "$tmp_ini"

  ok ".ini file adjusted."
}

create_desktop_entry() {
  local desktop_file desktop_dir icon_path exec_line env_prefix tmp_desktop

  desktop_file="$(desktop_path)"
  desktop_dir="$(dirname "$desktop_file")"

  icon_path="$INSTALL_DIR/icon.xpm"
  if [[ ! -f "$icon_path" ]]; then
    icon_path="$INSTALL_DIR/icon.png"
  fi
  if [[ ! -f "$icon_path" ]]; then
    warn "icon.xpm and icon.png were not found. The launcher will use the generic icon name."
    icon_path="jaspersoft-studio"
  fi

  if [[ "$FORCE_XWAYLAND" == "true" ]]; then
    env_prefix="env GDK_BACKEND=x11"
  else
    env_prefix="env"
  fi

  exec_line="$env_prefix \"$INSTALL_DIR/$APP_NAME\" %F"

  info "Creating launcher: $desktop_file"
  run_as_needed_for_path "$desktop_dir" mkdir -p "$desktop_dir"

  tmp_desktop="$(mktemp)"
  cat > "$tmp_desktop" <<DESKTOP
[Desktop Entry]
Version=1.0
Type=Application
Name=Jaspersoft Studio
GenericName=JasperReports IDE
Comment=Design and maintain JasperReports reports
Exec=$exec_line
Icon=$icon_path
Path=$INSTALL_DIR
Terminal=false
Categories=Development;IDE;Java;
StartupNotify=true
StartupWMClass=Jaspersoft Studio
DESKTOP

  run_as_needed_for_path "$desktop_file" cp "$tmp_desktop" "$desktop_file"
  rm -f "$tmp_desktop"
  run_as_needed_for_path "$desktop_file" chmod 0644 "$desktop_file"

  update-desktop-database "$desktop_dir" >/dev/null 2>&1 || true

  ok "Launcher created."
}

print_summary() {
  cat <<SUMMARY

╔══════════════════════════════════════════════════════╗
║  Installation/update completed                       ║
╚══════════════════════════════════════════════════════╝

Installation: $INSTALL_DIR
Executable:   $INSTALL_DIR/$APP_NAME
Launcher:     $(desktop_path)

Notes for KWin/Wayland:
- The launcher includes StartupWMClass=Jaspersoft Studio.
- The launcher uses GDK_BACKEND=x11 unless you run it with --no-xwayland.
- This helps KDE/Wayland correctly associate the icon for Eclipse/SWT apps.

SUMMARY
}

main() {
  need_linux
  parse_args "$@"

  echo ""
  echo "╔══════════════════════════════════════════════════════╗"
  echo "║  Jaspersoft Studio - Local installer                 ║"
  echo "╚══════════════════════════════════════════════════════╝"
  echo ""

  if [[ "$UNINSTALL" == "true" ]]; then
    uninstall_app
    exit 0
  fi

  ask_file_if_needed
  have_cmd tar || err "tar was not found."
  have_cmd find || err "find was not found."

  local tmp_dir src_dir
  tmp_dir="$(mktemp -d)"
  trap "rm -rf '$tmp_dir'" EXIT

  src_dir="$(extract_installer "$tmp_dir")"
  copy_installation "$src_dir"
  ensure_ini_parameters
  create_desktop_entry
  print_summary

  if [[ "$RUN_AFTER_INSTALL" == "true" ]]; then
    info "Starting Jaspersoft Studio..."
    exec "$INSTALL_DIR/$APP_NAME"
  fi
}

main "$@"
