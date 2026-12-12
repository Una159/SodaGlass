# Contributing

Contributions are welcome when they preserve SodaGlass' compatibility and reversibility rules.

## Before changing host integration

Do not add a private host class or selector based only on naming or visual resemblance. Target-specific integration should be supported by binary evidence or runtime diagnostics.

## Engineering rules

- Preserve original host controls and event delivery.
- Call original implementations before applying presentation changes where applicable.
- Prefer narrow component hooks over global UIView hooks.
- Keep every visual feature reversible.
- Fail closed when expected host structure is unavailable.
- Keep Settings and Diagnostics independent from host hook ownership.
- Do not turn geometry alone into a compatibility contract.

## Pull request checklist

A change should include:

- what host component or module changed;
- whether the change is build-verified, runtime-verified, or both;
- affected Soda Music/iOS versions;
- fallback behavior when the expected structure is absent;
- screenshots or diagnostics when the change is visual/runtime-specific;
- confirmation that native interaction still works.

## Build

```sh
make package FINALPACKAGE=1
```

A successful build verifies compilation and packaging only. Device validation remains separate.
