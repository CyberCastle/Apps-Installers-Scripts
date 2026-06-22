# Apps-Installers-Scripts

Collection of Bash scripts for Linux to install, update, and uninstall desktop applications.

Includes:

- `dbeaver-linux-autoupdater.sh`: installs/configures DBeaver update-on-launch flow.
- `drawio-linux-autoupdater.sh`: installs/configures Draw.io Desktop auto-updater flow.
- `jaspersoft-studio-local-installer.sh`: installs or updates Jaspersoft Studio from a local archive.

## Quick Start

Clone and make scripts executable:

```bash
git clone <your-repo-url>
cd Apps-Installers-Scripts
chmod +x dbeaver-linux-autoupdater.sh drawio-linux-autoupdater.sh jaspersoft-studio-local-installer.sh
```

## Usage

### DBeaver

Install/setup:

```bash
./dbeaver-linux-autoupdater.sh
```

Uninstall setup:

```bash
./dbeaver-linux-autoupdater.sh --uninstall
```

### Draw.io Desktop

Install/setup:

```bash
./drawio-linux-autoupdater.sh
```

Uninstall setup:

```bash
./drawio-linux-autoupdater.sh --uninstall
```

### Jaspersoft Studio

Install from a local `.tgz`/`.tar.gz`:

```bash
./jaspersoft-studio-local-installer.sh --file "$HOME/Downloads/js-studiocomm_7.0.6_linux_x86_64.tgz"
```

Optional: custom directory:

```bash
./jaspersoft-studio-local-installer.sh --install-dir "$HOME/.local/opt/jaspersoft-studio" --file /path/to/file.tgz
```

Optional: system launcher:

```bash
./jaspersoft-studio-local-installer.sh --desktop-scope system --file /path/to/file.tgz
```

Optional: disable forced XWayland:

```bash
./jaspersoft-studio-local-installer.sh --no-xwayland --file /path/to/file.tgz
```

KDE/Wayland note:

- The launcher includes `StartupWMClass=<Application Name>`.
- By default, the launcher uses `GDK_BACKEND=x11` (XWayland) to improve icon/window association in KWin (for DBeaver only).
- You can disable that behavior with `--no-xwayland`.

Optional: run after install:

```bash
./jaspersoft-studio-local-installer.sh --run --file /path/to/file.tgz
```

Uninstall:

```bash
./jaspersoft-studio-local-installer.sh --uninstall
```

Show help:

```bash
./jaspersoft-studio-local-installer.sh --help
```

## Notes

- Linux only.
- Some operations require `sudo`.
- The DBeaver and Draw.io Desktop scripts install a local auto-updater helper that checks the latest release on GitHub.
- The Jaspersoft script does not download binaries; you must provide the installer archive.

## License

This project is licensed under the Apache License 2.0. See `LICENSE` for details.
