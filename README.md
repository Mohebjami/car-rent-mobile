# nojoom-rent mobile

See the [project setup](../README.md) for local endpoints, service configuration, accounts and build commands.

- `lib/main.dart` sets up GoRouter, theming, application locale and Firebase listeners.
- `lib/core/navigation.dart` maps the five GoRouter tabs to the native `adaptive_platform_ui` bar on iOS 26 and later, a Cupertino tab bar on earlier iOS versions, and the existing nojoom-rent bar on Android and web. After adding the plugin, rebuild the iOS app once so Flutter registers its native view.
- `lib/core` contains the Dio client, Riverpod session and resource providers, storage, translations, form fields and shared UI.
- `lib/features/fleet` contains catalog browsing, favorites, pricing displays, date selection, availability and filters.
- `lib/features/booking` contains checkout, reservation history, the payment ledger and PDF export.
- `lib/features/account` contains authentication, preferences, booking messages, support and alerts.
- `lib/features/owner` contains fleet editing, availability, earnings and owner booking actions.
- `tool/icons.php` generates the launcher icon sizes from the nojoom-rent monogram. `tool/configure_ios.py` links a supplied Firebase iOS client file.

The app uses a device-local date picker and sends UTC timestamps. Rental and service charges come from the server. Provider-backed features use the server's catalog settings and native configuration. The browser build is for local review and keeps its session in memory.
# car-rent-mobile
