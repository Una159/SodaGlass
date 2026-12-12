# ADR 0002: Use version-gated host adapters

- Status: Accepted
- Scope: Compatibility architecture

## Context

Private host classes, selectors and view hierarchy may change between Soda Music releases.

## Decision

Target-specific assumptions are isolated behind version-scoped adapters. New host versions require structural evidence before being promoted to supported status.

## Consequences

- Host updates can be investigated without rewriting Settings or Diagnostics.
- Geometry alone is not accepted as a compatibility contract.
- Unknown structures fall back to host presentation.
- Compatibility status can be represented in `compatibility.json`.
