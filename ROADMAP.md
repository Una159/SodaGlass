# Roadmap

SodaGlass is maintained in lifecycle stages rather than by feature count alone.

## Current stage — productization

The current focus is completing the control center and stabilizing the confirmed 22.0.0 integration surface.

- Production-grade control center
- Component-level switches for confirmed native controls
- Immediate glass application for dynamic/reused views
- Reversible styling and visibility changes
- Runtime diagnostics and configuration export/import
- Build and package verification

## Mid term — stable adaptation

The goal is to reduce regression risk when Soda Music changes internal UI structure.

- Move remaining target-specific logic out of monolithic compatibility code
- Maintain a versioned compatibility matrix
- Add explicit adapter health checks
- Track class/selector/view-hierarchy drift
- Create repeatable device regression scenarios
- Separate confirmed integrations from experimental candidates
- Preserve host event delivery and fail closed on structural mismatch

## Long term — maintainable architecture

The goal is to make new host versions cheaper to support.

- Version-scoped adapters
- Narrow interfaces between Core, Native, Features, Settings and Diagnostics
- Reusable presentation profiles for buttons, navigation, playback and settings
- Structured migration path for new Soda Music releases
- Stable preference schema and backward-compatible configuration migration
- Release channels for stable and development builds when needed

## Maintenance stage

After feature work stabilizes, maintenance priorities are:

1. Compatibility fixes
2. Crash and layout regressions
3. Host UI changes
4. Performance and loading latency
5. Documentation and contributor workflow
6. New features only when they do not weaken the validated baseline

## Release gate

A release should not be described as stable until:

- CI build succeeds
- package metadata and artifacts verify
- target-device smoke test succeeds
- control center opens and closes correctly
- tab interaction remains native
- affected glass surfaces are visually checked
- restore/disable paths work
- no known high-impact regression remains
