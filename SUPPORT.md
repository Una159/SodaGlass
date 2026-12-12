# Support Policy

SodaGlass is maintained around verified host compatibility rather than indefinite support for every historical Soda Music release.

## Supported host versions

The current stable baseline is listed in `compatibility.json` and `COMPATIBILITY.md`.

A host version is supported only when it has passed the required validation level. A successful package build alone does not qualify a host version as supported.

## Maintenance priority

Issues are triaged in this order:

1. Crash or launch regression
2. Broken native interaction
3. Compatibility drift after a host update
4. Layout corruption or non-reversible styling
5. Loading latency and performance
6. Diagnostics and tooling
7. New features

## Support lifecycle

- **Stable** — actively maintained and eligible for release builds.
- **Validated** — structurally/runtime verified but not yet promoted to stable.
- **Experimental** — evidence exists, but the integration is not considered release-safe.
- **Unsupported** — no compatibility guarantee.

Old host versions may move to unsupported status when maintaining them would require weakening the current adapter or duplicating unsafe compatibility logic.

## Regression policy

A change must not be promoted as stable if it breaks:

- settings entry or exit;
- native tab interaction;
- component disable/restore behavior;
- dynamic glass loading;
- adapter health;
- package verification.

When a structural mismatch is detected, SodaGlass should prefer the host's original UI over an unverified fallback.
