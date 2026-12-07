# Contributing

Thank you for helping improve this independent macOS media client.

## Before opening a change

- Search existing issues and pull requests.
- Use an issue for substantial behavior, architecture, or user-interface changes before investing in an implementation.
- Keep changes focused and avoid unrelated formatting or dependency additions.
- Review licensing and provenance before adding or updating a bundled executable.
- Use only media fixtures that you created, that are openly licensed, or that you are authorized to redistribute.

## Development setup

Requirements:

- macOS 14 or newer
- Full Xcode installation
- Swift 6 toolchain

Run the native app checks locally on macOS:

```sh
./Scripts/install-local-tools.sh
swift format lint --strict --recursive Sources Tests Package.swift Scripts/render-app-icon.swift Scripts/render-dmg-background.swift
./Scripts/check-coverage.sh 92 83
swift build -Xswiftc -warnings-as-errors
swift run EucranteCoreChecks
make app
```

The Cloudflare website build runs its portable validation separately:

```sh
npm ci
npm run build
```

## Pull requests

- Add or update tests for behavioral changes.
- Explain the user-visible outcome and important tradeoffs.
- Update documentation when behavior, security boundaries, or API compatibility changes.
- Never include browser data, cookies, private URLs, downloaded media, signing identities, or provisioning profiles.
- Treat source URLs, filenames, helper output, metadata, and downloaded media as untrusted input.

By submitting a contribution, you agree that it is licensed under the Apache License 2.0 under the contribution terms in section 5 of that license. No separate contributor license agreement is currently required.

## Reporting security problems

Do not open a public issue for a suspected vulnerability. Follow the private reporting instructions in [SECURITY.md](SECURITY.md).
