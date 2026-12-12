# SodaGlass

> Native Liquid Glass enhancement for Soda Music on iOS.

SodaGlass is an Objective-C / Theos tweak for **汽水音乐 22.0.0**. It integrates with confirmed host UI components and applies a reversible Liquid Glass presentation while retaining the application's original controls and event delivery.

![Platform](https://img.shields.io/badge/platform-iOS%2026%2B-lightgrey)
![Target](https://img.shields.io/badge/Soda%20Music-22.0.0-lightgrey)
![Architecture](https://img.shields.io/badge/arch-arm64-lightgrey)
![Theos](https://img.shields.io/badge/build-Theos-lightgrey)
![License](https://img.shields.io/badge/license-MIT-lightgrey)

## Overview

The project focuses on native-feeling UI integration rather than replacing application behavior. Confirmed UIKit components are adapted in place; original controls, target/action chains and host navigation remain authoritative.

Current work covers the floating tab bar, selected-item glass lens, navigation/search surfaces, selected compact controls, settings, component visibility and runtime compatibility diagnostics.

## Compatibility

| Component | Target |
| --- | --- |
| Application | 汽水音乐 22.0.0 |
| iOS | 26+ |
| Architecture | arm64 |
| Package scheme | rootless |
| Toolchain | Theos / clang |

Compatibility is version-specific. Changes to host classes, selectors or view hierarchy in later application releases may require a new adapter.

## Features

- Native-style floating Liquid Glass tab bar
- Original `ESTabBar` / `ESTabBarItemContainer` interaction preservation
- Dynamic selected-item lens
- Tab transparency and per-item visibility controls
- Component-level navigation, search and compact-control adaptation
- Independent module switches with a global component switch
- Material, corner-radius and opacity configuration
- Two-finger long press settings entry
- Runtime component and compatibility diagnostics
- Reversible presentation changes with host-state fallback

## Design constraints

SodaGlass does not treat arbitrary rounded views as glass targets. Host integrations are accepted only when the component can be identified from the target binary or runtime diagnostics. Geometry is used as supporting context, not as the hook contract.

The tweak avoids replacing business logic. Where possible, visual layers are attached around the existing host control and removed cleanly when the feature is disabled or a structural check fails.

## Architecture

```text
Sources/
├── Core/          Shared preferences, constants and interfaces
├── App/           Application lifecycle and settings entry
├── Native/        Host-component adapters
├── Features/      User-facing feature modules
├── Settings/      Configuration UI
└── Diagnostics/   Runtime inspection and compatibility reporting
```

Detailed module boundaries and integration rules are documented in [ARCHITECTURE.md](ARCHITECTURE.md).

## Project lifecycle

SodaGlass is maintained as a long-lived compatibility project, not as a one-off visual patch.

- **Current / productization:** complete the control center, confirmed component switches, immediate dynamic-glass loading, reversible state, diagnostics, configuration management and release validation.
- **Mid term / stable adaptation:** maintain compatibility evidence, adapter health checks, regression scenarios and fail-closed fallbacks as Soda Music changes internal UI.
- **Long term / maintainability:** keep host-version adapters isolated, preserve stable preference schemas, reduce monolithic hook ownership and make new Soda Music versions cheaper to support.
- **Maintenance / release:** prioritize compatibility, crashes, layout regressions and performance before new features.

See [ROADMAP.md](ROADMAP.md) for lifecycle details and [COMPATIBILITY.md](COMPATIBILITY.md) for the validation matrix.

## Open source and maintenance

Repository: https://github.com/Una159/SodaGlass

- Contribution rules: [CONTRIBUTING.md](CONTRIBUTING.md)
- Compatibility policy: [COMPATIBILITY.md](COMPATIBILITY.md)
- Machine-readable compatibility: [compatibility.json](compatibility.json)
- Support lifecycle: [SUPPORT.md](SUPPORT.md)
- Security and privacy: [SECURITY.md](SECURITY.md)
- Architecture: [ARCHITECTURE.md](ARCHITECTURE.md)
- Architecture decisions: [docs/adr/](docs/adr/)
- Changelog: [CHANGELOG.md](CHANGELOG.md)

Tagged releases use the repository release workflow to verify version metadata, build the rootless package, export the shipped dylib, generate SHA-256 checksums, and publish the release artifacts.

Bug reports and compatibility reports should use the repository issue templates so that Soda Music version, iOS version, runtime evidence and reproduction steps are recorded consistently.

## Build

Requirements:

- macOS
- Theos
- iOS SDK supported by the selected Theos toolchain

Build a rootless package:

```sh
make package FINALPACKAGE=1
```

The main-branch GitHub Actions workflow builds the project and publishes the generated package artifacts. A successful build verifies compilation and packaging; target-device behavior is validated separately against the supported application version.

## Runtime access

After injection, long-press with **two fingers for approximately 0.8 seconds** from a normal application screen to open the SodaGlass settings interface.

Diagnostics report component identity, hierarchy, layout, control events and SodaGlass application state. They do not require account, subscription or user-content data.

## Scope

SodaGlass is an independent UI enhancement project and is not affiliated with the Soda Music development team.

The project does not implement account-entitlement modification, subscription unlocking, advertising-service modification, network interception or audio-authorization bypasses.

## License

Released under the [MIT License](LICENSE).
