# Core

Infrastructure shared by every SodaGlass module. Core must not import Settings, Native, Features, App, or Diagnostics.

Owns preferences, lifecycle-safe helpers, shared glass primitives, and module contracts. Target-app classes do not belong here.
