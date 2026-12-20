# Yggdrasil iOS port

This repository now contains a native iOS application alongside the original Android reference project.

## iOS implementation

- SwiftUI application and native VPN controls.
- Network Extension packet-tunnel provider.
- Yggdrasil Go mobile engine built as an iOS framework with gomobile.
- Editable peer URI list.
- GitHub Actions workflow that builds an unsigned IPA artifact.

The iOS implementation lives in `ios/`. The original Android project remains available in the repository.

## Requirements and limitations

Building and installing a VPN app on iOS is more restrictive than installing an ordinary app. The Network Extension packet-tunnel entitlement must be enabled for the App ID, and the app and extension must be signed with a provisioning profile that includes that entitlement. The unsigned CI artifact is useful for build verification, but it is not directly installable until signed.

Yggdrasil is an encrypted IPv6 overlay network, not an anonymity service. Direct peers can see your public IP address. Review the peers you configure.

## Build locally

On macOS with Xcode, Go 1.26+, and XcodeGen installed:

```bash
go install golang.org/x/mobile/cmd/gomobile@latest
gomobile init
mkdir -p ios/Frameworks
cd libs/yggdrasil-go
gomobile bind -target ios -o ../../ios/Frameworks/Yggdrasil.xcframework ./contrib/mobile
cd ../..
xcodegen generate --spec ios/project.yml --project ios/Yggdrasil.xcodeproj
xcodebuild -project ios/Yggdrasil.xcodeproj -scheme Yggdrasil -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO build
```

For a signed installable IPA, configure an Apple Developer team, the Network Extension entitlement, bundle identifiers, and provisioning profiles for both targets.
