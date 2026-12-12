# ADR 0003: Apply glass immediately to dynamic/reused views

- Status: Accepted
- Scope: Runtime presentation

## Context

Dynamic page titles, paging cells and reused controls may appear after the initial page scan, causing visible delayed glass application.

## Decision

Confirmed dynamic host classes receive immediate presentation handling from lifecycle/layout events instead of relying only on a later global traversal.

## Consequences

- Dynamic controls receive glass closer to first presentation.
- Hook scope stays limited to confirmed host classes.
- Global traversal remains a fallback/diagnostic mechanism rather than the only rendering trigger.
