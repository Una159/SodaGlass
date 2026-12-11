# Architecture

SodaGlass is organized around a small set of modules with explicit ownership. Host-application integration is kept separate from settings, diagnostics and reusable infrastructure so that target-version changes can be isolated without rewriting unrelated code.

## Modules

### Core
Shared preference access, constants and low-level interfaces. Core must not depend on feature or application modules.

### App
Application-level composition and lifecycle integration. This layer owns entry points such as window attachment and presentation of the SodaGlass settings interface.

### Native
Adapters for confirmed host components. Native code preserves the original control hierarchy and target/action chain wherever possible and limits changes to presentation, layout and visibility.

### Features
User-facing behavior built on Core and Native adapters. Features should remain independently switchable and reversible.

### Settings
The SodaGlass configuration interface. Settings communicates with runtime behavior through narrow callbacks rather than importing target hooks directly.

### Diagnostics
Runtime component inspection and compatibility reporting. Diagnostics is support infrastructure and must not be required for normal visual behavior.

## Dependency rules

```text
Core <- Native <- Features
Core <- Settings
Core <- Diagnostics
         ^       ^
         |       |
         +--- App
```

Lower-level modules must not import higher-level modules. Target-specific hooks belong in Native or a feature adapter, not in Settings or Diagnostics.

## Target validation

A host class or selector is considered a valid integration point only after it is confirmed from the target binary or runtime component diagnostics. Geometry can narrow an already identified component, but dimensions or screen position alone are not treated as a stable hook contract.

The current compatibility target is SchubertAppStore / 汽水音乐 22.0.0.

## Runtime safety

SodaGlass follows four rules when modifying host UI:

1. Preserve original controls and their event delivery.
2. Avoid global view hooks when a confirmed component can be targeted directly.
3. Keep visual changes reversible when a feature is disabled.
4. Fail back to the host presentation when structural assumptions no longer hold.

Build success verifies compilation and packaging only. Runtime compatibility is validated separately on the target application and device.
