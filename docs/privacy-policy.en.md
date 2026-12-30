# Splitway Privacy Policy

December 30, 2026. Applies to Splitway for Mac. Version 1.1 supports WireGuard. The information about OpenVPN, Outline and multiple active VPNs applies to version 1.2 and later.

## In short

Splitway does not collect data. The app has no accounts, analytics, ads or tracking, and it never contacts the developer's servers. We do not sell, use or disclose any user data to third parties for any purpose.

## What stays on your device

Splitway stores the following information locally on your Mac.

- **VPN profiles.** These include WireGuard private keys and, from version 1.2, OpenVPN certificates, keys and sign-in details or Outline access keys. Splitway stores profiles in Keychain without iCloud sync. Its network extension keeps a copy in the system keychain.
- **Tunnel names and routing settings**, including which apps use each profile.
- **Diagnostic log:** connection and disconnection times, errors and tunnel names. Keys are never written to the log. The log takes at most 2 MB, and old entries are deleted automatically.
- **Crash reports** that the system hands to the app on the device (the latest 20 at most).
- **Internal settings,** such as whether you have finished the first-run introduction.

## Network traffic

Your routing settings determine which connections go through each VPN server. You or your provider choose the server. Its operator determines how it handles traffic. The developer of Splitway cannot see your traffic.

Splitway identifies the app that opens a connection on your Mac. It does not send the developer the app’s identity, the sites you visit or a list of your connections.

If you use a hostname for your VPN server, your Mac looks up its address before the tunnel starts. For WireGuard, the profile can specify DNS servers. From version 1.2, OpenVPN uses the DNS servers supplied by the VPN server. If none are usable, Splitway sends DNS queries through the tunnel to 1.1.1.1. Outline also uses 1.1.1.1 through the tunnel. The DNS resolver receives the names you look up.

## Updates

Splitway checks for new versions by asking GitHub, where its releases are published, for the list of versions. It does this when you choose Check for Updates… and, if you allow it, automatically once a day: Splitway asks for your permission on the second launch, and you can change it in Settings at any time. As with any website visit, GitHub sees your IP address and the name and version of the app; Splitway adds nothing else to the request. If you agree to install an update, Splitway downloads it from GitHub too. GitHub handles this data under the GitHub Privacy Statement.

## Permissions

- **VPN configuration** — to connect tunnels.
- **Network extension** — to route the traffic of the chosen apps. Splitway reads the list of installed apps and their signatures to show them to you when you choose and to recognize the chosen apps.

## When data leaves the device

You can export or share the following files. You choose who receives them.

- **Tunnel exports** can include private keys and, from version 1.2, OpenVPN usernames and passwords or Outline access keys. Splitway warns you before export. Keep these files private.
- **Log export** — a text file.
- **Crash report** — an archive with the log and system reports that you send through the Share menu.

If you send a report to the developer yourself, it is used only to find and fix the problem and is never passed to third parties.

If "Share With App Developers" is turned on in System Settings, Apple may share crash reports and usage statistics with developers. This is governed by Apple's privacy policy. You can turn this setting on or off in System Settings under Privacy & Security.

## Retention and deletion

You can remove the data stored by Splitway on your Mac.

- Deleting a tunnel removes its configuration and saved credentials.
- Clear Log erases the log.
- Uninstall Splitway… in Settings erases the tunnels with their keys, including the copy in the system keychain, the VPN configurations, the app's data and the network extension. Moving the app to the Trash leaves all of this in place.

The developer has none of your data, so no separate deletion request is needed. If you have sent us a crash report, write to us and we will delete it.

## Changes to this policy

A new version is published on this page with a new date.

## Contact

You can reach the developer through the support page on the app's website or through the project's GitHub Issues.
