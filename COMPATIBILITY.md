# Compatibility

SodaGlass uses version-gated host adapters. A successful build does not imply runtime compatibility.

## Supported baseline

| Area | Status |
| --- | --- |
| Soda Music | 22.0.0 validated target |
| iOS | 26+ project target |
| Architecture | arm64 |
| Package | rootless |
| Toolchain | Theos / clang |
| Runtime validation | Required on device |

## Validation levels

- **Build verified** — source compiles and package artifacts pass CI validation.
- **Structure verified** — expected host classes, selectors and view hierarchy are present.
- **Runtime verified** — affected feature behaves correctly on a target device.
- **Stable** — repeated runtime verification shows no regression across normal navigation and reuse cycles.

## Compatibility rules

A new Soda Music version is not marked supported until the following are checked:

1. Settings entry opens and exits correctly.
2. Bottom tab bar resolves the expected five host controls.
3. Native target/action delivery remains intact.
4. Dynamic glass surfaces load without visible delay.
5. Component-level switches restore host appearance when disabled.
6. Hidden tabs reflow correctly and always leave at least one tab available.
7. Playback, search, navigation and settings surfaces pass runtime diagnostics.
8. No crash or layout corruption appears during repeated page transitions.

If a structural assumption fails, SodaGlass must fall back to the host presentation rather than guess a replacement.
