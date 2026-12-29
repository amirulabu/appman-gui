<img src="assets/icon.svg" width="64" height="64" alt="">

# appman-gui

[Download the latest Linux AppImage](https://github.com/amirulabu/appman-gui/releases/latest) · [Release history](https://github.com/amirulabu/appman-gui/releases)

Browse, install and update AppImages on Linux with a Flutter desktop client for [AM and AppMan](https://github.com/ivan-hc/AM). The release includes AppMan for user-local installs, so you can get started without installing a separate package manager.

Make the downloaded AppImage executable with `chmod +x AppMan-GUI-*-x86_64.AppImage`, then double-click it to launch.

## Screenshots

![Explore showing six random AppImage picks, a Reroll button and creative tools](assets/screenshots/explore.png)

| Application details | Settings |
| --- | --- |
| [![Krita installation page with package information and source links](assets/screenshots/details.png)](assets/screenshots/details.png) | [![Appearance and package manager choices with bundled AppMan selected](assets/screenshots/settings.png)](assets/screenshots/settings.png) |

## Getting started

**Settings → Package manager** offers Auto (installed AppMan, installed AM, then bundled AppMan), explicit installed managers, or Bundled. An absolute executable override takes precedence.

Bundled AppMan shares the normal AppMan configuration and installed inventory. On first use it initializes the standard configuration with `~/Applications` when no location is configured. It does not install a global command, register shell completions or register URL handlers. System-wide installs require a separately configured AM. The catalog and downloads require network access, and the CLI uses host shell utilities.

Explore shows six random catalog picks with descriptions where available. Reroll draws a fresh set without reusing the previous six when the catalog has at least twelve apps. Applications come from third parties. Use them at your own risk.

## Run

For development with `flutter run`, install Flutter with Linux desktop support, AppMan or AM, GIO and the util-linux `script` command. Run as your normal desktop user.

```sh
flutter pub get
flutter run -d linux
```

Use **Ctrl K** to search and **Escape** to clear the search. Explore uses a disk cache. Refresh reloads the catalog and inventory from your CLI. Installed shows AppImages only, including supported inventory entries outside the default catalog. Open is available for apps with matching desktop entries.

The GUI asks for confirmation before running the AppImage installer or removing a package. The operation dialog accepts CLI replies and shows the command output. Never type credentials into the log dialog. System-wide operations requiring interactive elevation may need to be completed in a terminal.

## Check the project

```sh
flutter analyze
flutter test
flutter build linux --debug
```

Tests use fixtures and temporary executables for package operations. They do not install or remove apps.

## Updates and settings

Open **Updates** to review the current inventory. **Check releases** contacts the GitHub API only for recognized GitHub release URLs in installed version files. These are upstream release comparisons. Other sources, custom version schemes and rate-limited checks may require the CLI. **Check and update** and **Update all** ask for confirmation before running each eligible package's updater by name. Locked entries, applications without an AM updater and non-AppImage packages are excluded. The CLI determines which release to install.

**Settings** saves the theme, manager preference and optional absolute executable path under the XDG configuration directory. Select only executables you trust. AM installation and removal run in a separate terminal for authentication. Supported terminals include GNOME Terminal, Konsole, Xfce Terminal and xterm. The GUI never needs to run as root.

| Shortcut | Action |
| --- | --- |
| Ctrl K | Focus search |
| Escape | Clear search |
| F5 | Refresh inventory and catalog |
| Ctrl , | Settings |

## Build the x86-64 AppImage

Run `./tool/package.sh` from a Linux Flutter development environment with curl, rsvg-convert, sha256sum and mksquashfs installed. It downloads a pinned [AM revision](https://github.com/ivan-hc/AM/tree/fcfbe35ae9878b0a0dd16ebea940ad9e88e1db0f) and packages the modified AppMan 11-2 shell source, modules, notice and GPLv3 license in `usr/lib/appman-gui`. It builds the release bundle and checks the downloaded AppImage runtime against a pinned digest. If the upstream continuous runtime changes, verify the new release before updating the digest.

The output is `build/AppMan-GUI-x86_64.AppImage`. Run `sha256sum -c build/AppMan-GUI-x86_64.AppImage.sha256` from the project root. The package includes Flutter and the app. It uses the host's GTK 3, GLib, graphics drivers and CLI tools. If FUSE is unavailable, use `--appimage-extract-and-run`.

## License

AppMan GUI is licensed under the [GNU General Public License](LICENSE), version 3 or any later version (`GPL-3.0-or-later`). The bundled AppMan scripts and other third-party components retain their respective licenses.
