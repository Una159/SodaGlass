# ADR 0001: Preserve native controls and event delivery

- Status: Accepted
- Scope: Host interaction architecture

## Context

SodaGlass visually enhances confirmed Soda Music controls. Replacing native controls would increase compatibility risk and could break navigation, selection state or target/action delivery.

## Decision

SodaGlass preserves the original host controls and native event chain. Presentation layers may be added around them, but the host remains authoritative for interaction.

## Consequences

- Native target/action delivery is retained.
- Visual code must be reversible.
- Synthetic replacement controls are avoided when an original host control exists.
- Adapter health checks can fail closed without taking over host navigation.
