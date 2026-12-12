# Security and Privacy

SodaGlass is a UI enhancement project. Its normal operation should not require collecting account credentials, subscription information, personal messages, listening history, or other user-content data.

## Diagnostics

Runtime diagnostics inspect UI structure, class names, layout, visibility, control events and SodaGlass application state. Diagnostic output should avoid collecting user content wherever possible.

Before sharing a diagnostic log publicly, review it for unexpected personal information originating from the host application.

## Reporting a security issue

Do not publish a security-sensitive issue with credentials, tokens, private user data or exploit material in a public issue.

For ordinary crashes, compatibility failures and UI regressions, use the repository issue templates.

## Scope boundaries

SodaGlass does not intend to provide:

- account entitlement modification;
- subscription unlocking;
- credential interception;
- network traffic interception;
- audio authorization bypasses.

Security fixes should preserve these boundaries.
