# Clipy Development Guidelines

These initial guidelines focus on a familiar macOS interface and user privacy.
We will expand them as the project evolves.

## macOS interface

Prefer standard macOS controls and interactions. Use native controls as the reference for custom views such as the menu search field. When changing a menu, compare its appearance and behavior with `NSMenu` under the same conditions.

Clipy uses `AlternativeMenu` so users can switch input sources and compose text while a search menu stays open. See the [package README](Packages/AlternativeMenu/README.md) and [menu development guidelines](Packages/AlternativeMenu/AGENTS.md).

## Privacy

Clipboard history and snippets may contain sensitive information. Follow the [privacy policy](PRIVACY.md) when changing how Clipy stores, transmits, or logs data. Keep clipboard and snippet contents out of analytics events and crash reports.
