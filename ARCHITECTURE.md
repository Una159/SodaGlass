# SodaGlass architecture

SodaGlass uses Vitrine only as an engineering reference. Its product design, Spotify-specific code, naming and feature implementation are not copied.

## Dependency direction

Core <- Settings <- Features <- App
Core <- Native <- Features
Core <- Diagnostics <- App

Lower layers must not import higher layers. Target-app hooks live only in Native/Features. Settings owns SodaGlass UI only. Diagnostics is optional support tooling.

## Hook rule

A SchubertAppStore hook is accepted only when its class/selector is confirmed by the decrypted 22.0.0 binary or by component diagnostics. Geometry may narrow a confirmed component; geometry alone must not invent a target.

## Runtime rule

Existing original controls and target/action chains are preserved. Visual wrappers must be reversible. Turning a feature off restores the original state rather than leaving hidden views, constraints, or associated glass behind.

## Migration

The legacy Tweak.m and SGTheme.m remain the compatibility implementation while code is migrated module-by-module. A migration is complete only after the main-branch build succeeds and device behavior is revalidated.
