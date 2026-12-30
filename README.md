<p align="center"><img src="Site/images/icon-256.png" width="128" height="128" alt="Splitway icon"></p>

<h1 align="center">Splitway</h1>

<p align="center"><strong>VPN only for the apps that need it.</strong><br>
A free, open-source VPN client for Mac with per-app split tunneling.</p>

<p align="center">
<a href="https://github.com/facelessdiplomat/splitway/releases/latest/download/Splitway.dmg">Download for Mac</a> ·
<a href="https://facelessdiplomat.github.io/splitway/">Website</a> ·
<a href="README.ru.md">Русский</a>
</p>

<p align="center"><img src="Site/images/main-en.png" width="720" alt="The Splitway window with a tunnel that routes only Safari and Terminal"></p>

## What it does

Splitway 1.2 for Mac supports WireGuard®, OpenVPN and Outline. Run a primary VPN alongside separate VPNs for individual apps. Version 1.1 supports one active WireGuard profile at a time.

- **App selection.** Pick apps and command-line tools. A child process uses its own rule first, then the rule for its nearest selected parent.
- **DNS follows the app.** Each profile has its own DNS settings and answer cache.
- **Block on failure.** By default, an unavailable app tunnel blocks new connections covered by its routes. You can change this per profile.
- **All traffic when you need it.** WireGuard profiles can also exclude private networks.
- **Your keys stay yours.** No accounts, no analytics, no developer servers. Keys live in the Keychain.
- Menu bar, launch at login, Shortcuts and Siri, English and Russian.

## Install

1. Download the latest [Splitway.dmg](https://github.com/facelessdiplomat/splitway/releases/latest/download/Splitway.dmg). Releases are signed with Developer ID and notarized by Apple.
2. Drag Splitway to Applications — the network extension starts only from there.
3. On first launch, allow the extension in System Settings › General › Login Items & Extensions › Network Extensions.
4. Import a tunnel, allow the VPN configuration when macOS asks, and connect.

Requires macOS 26 or later on Apple silicon or Intel.

## Mac profiles

OpenVPN, Outline and simultaneous profiles require version 1.2 and its updated network extension.

- **WireGuard** uses existing `.conf` files.
- **OpenVPN** accepts self-contained `.ovpn` TUN profiles with an inline CA, one of `tls-auth`, `tls-crypt` or `tls-crypt-v2`, and modern AEAD ciphers. Supply credentials at import if requested. Only the first remote is used. The server certificate must include a matching subject alternative name.
- **Outline** accepts a static `ss://` key from the clipboard or a `.ss` file. Dynamic keys and plugins are unsupported. Each TCP or UDP flow connects on demand, so the connected status alone does not validate the key.

Use the editor to select apps. Splitway controls routing and uses the DNS servers pushed by OpenVPN. Without usable pushed DNS, and for Outline, it sends DNS through the tunnel to `1.1.1.1`. Exports can contain passwords and private keys. iPhone and iPad builds still use WireGuard only.

### Using several VPNs at once

1. Set the first profile to **Primary VPN** in the editor and connect it.
2. In another profile, choose **Selected apps**, add your browser, save and connect. You can connect a third profile for your messaging app.
3. Check the active profiles in the menu bar. Switching the primary VPN leaves app profiles running. Without a primary VPN, unassigned apps use their regular connection.

An app can belong to one active app profile at a time. WireGuard still respects `AllowedIPs`. See the [routing rules and test plan](docs/features/ConcurrentProfiles.md) in Russian.

## How it works

A transparent proxy (`NETransparentProxyProvider`) picks a profile for each TCP or UDP flow by its source app. Each app profile uses a separate gVisor network stack. macOS routes the remaining flows, including traffic covered by the primary VPN’s packet tunnel.

The app is Swift 6 with SwiftUI; the engine is Go behind a small C API. The design documents are in Russian: start with [docs/02-architecture.md](docs/02-architecture.md), and see the full list in [README.ru.md](README.ru.md#документация).

## Build from source

You need Xcode 27, Go 1.27, SwiftLint and XcodeGen (`brew install swiftlint xcodegen go`).

```bash
Scripts/bootstrap.sh
```

```bash
Scripts/check.sh
```

`bootstrap.sh` installs the git hooks, builds `TunnelCore.xcframework` and generates `Splitway.xcodeproj`; `check.sh` runs the linters, Go and Swift tests, the macOS build and, when Xcode has an iPhone simulator, the iOS build with its integration tests. To run your own signed build, set your team and bundle ID prefix (`DEVELOPMENT_TEAM`, `SPLITWAY_BUNDLE_ID_PREFIX`) in `project.yml`: a network system extension needs a signing identity with the Network Extension and System Extension capabilities, and it activates only from `/Applications`.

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
