# Architecture

SodaGlass is an Objective-C / Theos tweak organized around explicit module ownership. Target-specific integration is isolated from settings, diagnostics, and reusable infrastructure so that a host-app update can be investigated without rewriting unrelated code.

The current validated host target is **SchubertAppStore / 汽水音乐 22.0.0**.

## Module map

```text
Sources/
├── Core/                 shared preferences, constants, contracts
├── App/                  lifecycle composition and settings entry
├── Native/
│   └── TabBar/           confirmed ESTabBar host adapter
├── Features/             user-facing behavior built on Native adapters
├── Settings/             SodaGlass control center
└── Diagnostics/          runtime inspection and compatibility evidence
```

Legacy code in `Tweak.m` and `SGTheme` remains part of the migration boundary. New target-specific responsibilities should move behind narrow module interfaces rather than expanding the monolithic hook layer.

## Dependency direction

```text
Core <- Native <- Features
Core <- Settings
Core <- Diagnostics
         ^       ^
         |       |
         +--- App
```

Lower-level modules must not import higher-level modules. Settings and Diagnostics must not own host hooks. App composes modules but should not duplicate their target-specific implementation.

## Core

`Sources/Core` owns preference access, plugin constants, and low-level contracts shared across modules. It must remain independent of host UI classes and feature implementations.

## App

`Sources/App` owns application lifecycle integration and the settings entry point. The current entry attaches a two-finger long-press gesture to application windows and presents the settings controller through a narrow runtime interface.

App does not own Liquid Glass rules or host component discovery.

## Native

`Sources/Native` contains adapters for components that have been confirmed from the target binary or runtime diagnostics. A Native adapter translates unstable host implementation details into a small SodaGlass-facing contract.

### Native/TabBar

`Sources/Native/TabBar/SGNativeTabBar` is the integration boundary for the confirmed Soda Music bottom bar.

Confirmed host types:

- `ESTabBarController_swift.ESTabBar`
- `ESTabBarController_swift.ESTabBarItemContainer`

The adapter currently owns:

1. Resolution and validation of the host `ESTabBar` class.
2. Installation of the host `layoutSubviews` integration point.
3. Version-gated access to confirmed object fields used by the 22.0.0 presentation path.
4. Discovery of the five original `ESTabBarItemContainer` controls.
5. Stable left-to-right ordering of those original controls before they are consumed by layout, visibility, proxy, and selected-lens behavior.

### TabBar hook contract

The hook preserves host execution order:

```text
ESTabBar.layoutSubviews
        │
        ├── original host implementation
        │
        └── SGNativeTabBarLayoutHandler
                 │
                 └── SodaGlass presentation/layout refresh
```

The original implementation is invoked before SodaGlass performs its presentation pass.

The Native adapter **does not synthesize tab selection, replace the five host controls, or take ownership of their target/action chain**. Navigation remains owned by Soda Music. SodaGlass may alter presentation, visibility, or layout only after the original controls have been identified.

If the expected host class, object field, or five-control structure is unavailable, callers must treat that as an unsupported structural state and fall back rather than inventing controls or guessed selectors.

## Features

`Sources/Features` is the destination for independently switchable user-facing behavior built on Core and Native contracts.

A feature should:

- have one clear responsibility;
- be reversible when disabled;
- avoid owning host discovery already provided by Native;
- preserve the host application's event delivery;
- fail closed when its structural assumptions are not satisfied.

## Settings

`Sources/Settings` owns the SodaGlass control center. It communicates with runtime behavior through narrow callbacks and shared preferences rather than importing target hooks.

Settings is presentation and configuration infrastructure; changing a setting must not require Settings to understand private host classes.

## Diagnostics

`Sources/Diagnostics` owns component inspection, binary-indexed evidence, runtime view-tree reporting, and compatibility diagnostics.

Diagnostics supports development and validation but is not a prerequisite for normal visual behavior. Production UI behavior must not depend on a diagnostic picker or an unbounded runtime scan.

## Target validation policy

A host class, selector, field, or component is accepted as an integration point only after it is supported by the target binary or runtime diagnostics.

Evidence priority:

1. Decrypted target binary and confirmed class/method/type information.
2. Runtime diagnostics from the target application.
3. Geometry only as supporting context after component identity is established.

Dimensions, rounded corners, view position, or visual resemblance alone are not stable hook contracts.

Target-specific assumptions should be kept inside Native adapters whenever practical.

## Runtime safety invariants

SodaGlass follows these invariants when modifying host UI:

1. Preserve original controls and their event delivery.
2. Call the original host implementation when intercepting lifecycle/layout methods.
3. Avoid global view hooks when a confirmed component can be targeted directly.
4. Do not create synthetic navigation controls when the host control already exists.
5. Keep visual changes reversible when a feature is disabled.
6. Bound runtime traversal and validate object/class assumptions before use.
7. Fall back to the host presentation when structural assumptions no longer hold.
8. Keep diagnostics out of the normal rendering path.

## Bottom-bar ownership boundary

The bottom-bar implementation is intentionally split:

```text
Soda Music
  owns ESTabBar + five ESTabBarItemContainer controls
  owns navigation state and target/action delivery
              │
              ▼
Native/TabBar
  identifies host components
  validates version-sensitive fields
  supplies ordered original controls
  forwards post-layout callback
              │
              ▼
SodaGlass presentation layer
  floating glass container
  visibility/reflow
  selected-item lens
  reversible visual state
```

This boundary is deliberate: visual enhancement may evolve without turning SodaGlass into a replacement tab-bar controller.

## Build and runtime validation

A successful GitHub Actions/Theos build verifies compilation and packaging only. It does **not** prove target-app compatibility or visual correctness.

A change is considered runtime-validated only after the produced package is installed against the intended Soda Music version and the affected behavior is checked on-device. Binary evidence, build status, and device validation should therefore be reported separately.

## Migration direction

The current refactor is incremental:

- keep `Tweak.m` as a composition/compatibility shell while responsibilities are extracted;
- move confirmed host integration into `Sources/Native`;
- move self-contained user-facing behavior into `Sources/Features`;
- keep Settings and Diagnostics independent from host hook implementation;
- compile after meaningful migration steps before continuing.

Large rewrites that simultaneously replace host integration, visual behavior, and settings contracts are intentionally avoided. The priority is preserving known-good runtime behavior while reducing coupling.
