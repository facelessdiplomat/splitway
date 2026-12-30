<p align="center"><img src="Site/images/icon-256.png" width="96" height="96" alt="Splitway icon"></p>

<h1 align="center">Splitway</h1>

<p align="center">
  <strong>A different VPN for each app on Mac</strong><br>
  Use WireGuard® for your Mac, OpenVPN for Firefox and Outline for Telegram at the same time.
</p>

<p align="center">
  <a href="https://github.com/facelessdiplomat/splitway/releases/latest/download/Splitway.dmg"><strong>Download for Mac</strong></a> ·
  <a href="https://github.com/facelessdiplomat/splitway/releases/latest">What’s new in 1.2.1</a> ·
  <a href="https://facelessdiplomat.github.io/splitway/">Website</a> ·
  <a href="README.ru.md">Русский</a>
</p>

<p align="center">
  <img src="Site/images/main-en.png" width="860" alt="Splitway with three active VPNs. Stockholm is the primary VPN, Firefox uses Prague and Telegram uses Amsterdam."><br>
  <em>Three active profiles in a Splitway demo, with the Firefox profile selected.</em>
</p>

## Three VPNs on one Mac

Splitway is a free, open-source VPN client with per-app split tunneling. Run a primary VPN alongside separate VPNs for individual apps. Use profiles from your VPN providers or your own servers.

| Traffic | Profile | Protocol | VPN role |
| --- | --- | --- | --- |
| Other apps | Stockholm | WireGuard | Primary VPN |
| Firefox | Prague | OpenVPN | Selected apps |
| Telegram | Amsterdam | Outline | Selected apps |

App rules take priority. When you switch the primary VPN, Firefox and Telegram keep their own connections. Turn the primary VPN off and other apps use your Mac’s usual routes.

<details>
<summary>View the Telegram profile in dark mode</summary>

<p align="center">
  <img src="Site/images/apps-en.png" width="860" alt="Splitway in dark mode. Telegram uses Outline in Amsterdam while Stockholm and Prague remain connected.">
</p>
</details>

## Install

**macOS 26 or later · Apple silicon or Intel.** Releases are signed with Developer ID and notarized by Apple.

**Using 1.2?** Choose **Splitway › Check for Updates…** to install 1.2.1.

> **Upgrading from 1.1?** The signing keys changed. [Install 1.2.1 manually over your existing copy](https://facelessdiplomat.github.io/splitway/en/support.html#upgrade). **Do not choose Uninstall Splitway…** in Settings. It deletes your profiles and keys.

1. Download and open [Splitway.dmg](https://github.com/facelessdiplomat/splitway/releases/latest/download/Splitway.dmg). Drag Splitway to Applications. The network extension starts only from there.
2. Open Splitway and allow the extension in System Settings › General › Login Items & Extensions › Network Extensions.
3. Click **+** and choose a profile type. Allow the VPN configuration when macOS asks.

### Add a profile in 1.2.1

- Select **WireGuard** for a `.conf` file or **OpenVPN** for an `.ovpn` file.
- For Outline, copy your static `ss://` key to the clipboard, then choose **+ › Outline**.
- For a `.ss` file or ZIP archive, choose **+ › Import File or ZIP Archive…**. You can also use **Paste from clipboard** for a copied configuration.

### Set up the three profiles

1. Edit **Stockholm**, set **VPN role** to **Primary VPN**, save and connect. WireGuard only routes traffic covered by `AllowedIPs`. For a full tunnel, use a profile with default routes. You can exclude private networks.
2. In **Prague**, select **Selected apps**. Click **Choose Apps…**, add Firefox, save and connect.
3. Repeat for **Amsterdam** with Telegram. Check all three connections in the menu bar.

Each app can belong to one active app profile. If a rule conflicts, remove the app from the other profile or disconnect that profile. Changes apply to new connections. Reopen the app if it keeps using the old route.

## Supported profiles

OpenVPN, Outline and simultaneous connections require Splitway 1.2 or later and its updated network extension on Mac. The personal builds for iPhone and iPad support WireGuard only.

- **WireGuard** accepts `.conf` files and keeps your existing profiles.
- **OpenVPN** accepts self-contained `.ovpn` TUN profiles with AEAD ciphers, an embedded CA certificate and one of `tls-auth`, `tls-crypt` or `tls-crypt-v2`. Enter credentials during import if prompted. Splitway uses the first server and checks its name or IP against the certificate’s subject alternative names. External files, scripts and TAP are unsupported.
- **Outline** accepts a static `ss://` key from the clipboard or a `.ss` file. Dynamic keys and plugins are unsupported. TCP and UDP connections open on demand. To verify the key, open a site through the profile.

**Keep exported files private.** They can contain passwords and private keys.

## Routing and privacy

- **Apps and command-line tools.** A child process uses its own rule first, then the rule of its nearest selected parent.
- **DNS per profile.** Each profile has its own settings and DNS cache. Splitway controls routing and uses the DNS servers supplied by OpenVPN. If none are usable, it sends DNS requests through the tunnel to `1.1.1.1`. Outline also uses `1.1.1.1` through the tunnel.
- **Block on failure.** If an app tunnel stops responding, Splitway blocks new connections covered by its routes by default. You can change this per profile.
- **Local storage.** Keys stay in Keychain. Splitway has no accounts, analytics or developer-operated VPN servers.

Splitway supports the menu bar, launch at login, Shortcuts and Siri. The interface is available in English and Russian.

## How it works

A transparent proxy (`NETransparentProxyProvider`) picks a profile for each TCP or UDP flow by its source app. Each app profile uses a separate gVisor network stack. macOS routes the remaining flows, including traffic covered by the primary VPN’s packet tunnel.

The app uses Swift 6 and SwiftUI. The engine is written in Go and exposes a small C API. The technical documentation is in Russian. See the [architecture](docs/02-architecture.md), [profile formats](docs/features/TunnelProfiles.md), [routing rules and test plan](docs/features/ConcurrentProfiles.md) or the [full documentation index](README.ru.md#документация).

## Build from source

You need Xcode 27, Go 1.27, SwiftLint and XcodeGen (`brew install swiftlint xcodegen go`).

```bash
Scripts/bootstrap.sh
```

```bash
Scripts/check.sh
```

`bootstrap.sh` installs the Git hooks, builds `TunnelCore.xcframework` and generates `Splitway.xcodeproj`. `check.sh` runs the linters, Go and Swift tests and the macOS build. If Xcode has an iPhone simulator, it also builds the iOS app and runs its integration tests.

For your own signed build, set your team and bundle ID prefix (`DEVELOPMENT_TEAM`, `SPLITWAY_BUNDLE_ID_PREFIX`) in `project.yml`. The network system extension needs a signing identity with the Network Extension and System Extension capabilities. It activates only from `/Applications`.

## Build for your iPhone

The same code builds for iPhone and iPad, but only for your own devices: there is no App Store, TestFlight or IPA release. iOS lets only device management choose apps for a VPN, so instead of apps the iPhone build chooses services: all traffic goes through the tunnel, or only the selected services do — 15 built-in ones such as Telegram, YouTube and ChatGPT, plus your own domains and networks. Everything else stays on your usual connection. The iPhone build also imports tunnels from QR codes and has a Control Center switch and Shortcuts. iPad runs the same app but is not tested.

You need:

- a paid Apple Developer Program membership: a free Apple ID cannot sign the Network Extension;
- Developer Mode on the iPhone (Settings › Privacy & Security › Developer Mode) and the iPhone paired with the Mac: connect it with a cable, unlock it and trust the Mac;
- your team and bundle ID prefix in `project.yml`, as for the Mac build above.

After `Scripts/bootstrap.sh`, connect the iPhone and run:

```bash
Scripts/install-ios-app.sh
```

It builds Splitway in the Release configuration, signed for development, and installs it on the connected iPhone or iPad; pass the device name or UDID when several are connected. You can also open `Splitway.xcodeproj` in Xcode, choose the `iOSApp` scheme and your device, and click Run.

A development profile lasts up to a year and only while the membership is paid. When it expires, Splitway stops opening: install it again the same way, and your tunnels and settings stay.

## Contributing

Bug reports and pull requests are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md). Report security problems privately as described in [SECURITY.md](SECURITY.md).

## License

Splitway is released under the [GNU General Public License v3.0](LICENSE). Third-party components keep their own licenses, listed in the app under Settings › Licenses.

“WireGuard” is a registered trademark of Jason A. Donenfeld. Splitway is not affiliated with or endorsed by the WireGuard project.
