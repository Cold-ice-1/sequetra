# Third-Party Notices

This file records the open-source components used by Sequetra and their
licenses, as required by their license terms.

## flutter_liquid_glasses 0.1.3

- Source: https://pub.dev/packages/flutter_liquid_glasses
- Repository: https://github.com/losewayy/flutter_liquid_glasses
- License: Apache License 2.0 (https://pub.dev/packages/flutter_liquid_glasses/license)
  — verified against the LICENSE file shipped in version 0.1.3.
- Used by: `lib/ui/glass_adapter.dart` (the Dock's single glass layer and
  the glass lab verification page). The package bundles its own
  `liquid_glass.frag` shader. It refracts only on Impeller
  (`ImageFilter.shader`); on other backends it degrades to blur + tint —
  the fallback is honest and never presented as refraction.
- NOTICE (verbatim, as shipped in the package repository):

  > flutter_liquid_glasses
  > Copyright 2026 flutter_liquid_glasses contributors
  >
  > This product includes algorithms and implementation details ported from
  > AndroidLiquidGlass (https://github.com/Kyant0/AndroidLiquidGlass),
  > Copyright 2025 Kyant, licensed under the Apache License 2.0.
  >
  > The liquid_glass.frag shader, the interactive highlight model, the
  > closed-form damped spring parameters and the drag/press lens coupling
  > are line-level ports of the corresponding Kyant backdrop library sources
  > (LiquidGlass.kt, InteractiveHighlight.kt, ColorFilter.kt and the catalog
  > springs). See README.md for the fidelity notes and known deviations.

- The Kyant AndroidLiquidGlass library is Copyright 2025 Kyant, licensed
  under the Apache License 2.0
  (https://github.com/Kyant0/AndroidLiquidGlass/blob/kmp/LICENSE).

## shared_preferences 2.5.6

- Source: https://pub.dev/packages/shared_preferences
- License: BSD 3-Clause (https://pub.dev/packages/shared_preferences/license)
  — verified against the LICENSE file shipped in version 2.5.6.
- Used by: `lib/data/repos.dart`, `lib/data/services.dart` and
  `lib/theme/theme_store.dart` (all module persistence goes through
  SharedPreferences).

## dynamic_color 1.9.0

- Source: https://pub.dev/packages/dynamic_color
- License: Apache License 2.0 (https://pub.dev/packages/dynamic_color/license)
  — verified against the LICENSE file shipped in version 1.9.0.
- Used by: `lib/main.dart` only (`DynamicColorBuilder` feeds the system
  dynamic color seeds into the theme store).

## material_color_utilities 0.13.0

- Source: https://pub.dev/packages/material_color_utilities
- License: Apache License 2.0 (https://pub.dev/packages/material_color_utilities/license)
  — verified against the LICENSE file shipped in version 0.13.0.
- Used by: `lib/theme/scheme_factory.dart` (direct import; the Material 3
  color algorithms behind the theme schemes). It is also a dependency of
  `dynamic_color`.

## Why liquid_glass_renderer is NOT used

- `liquid_glass_renderer` was rejected for this integration: it requires
  `io.flutter.embedding.android.EnableFlutterGPU` in AndroidManifest
  (Flutter GPU preview API), and the workflow change that would carry that
  configuration cannot be written from this environment (writing
  `.github/workflows/ci.yml` returns 403). Without the flag the package
  degrades to `FakeGlass` — a plain `BackdropFilter` blur — and plain blur
  must not be presented as real refraction. `flutter_liquid_glasses` needs
  no manifest flag: it refracts through Impeller's `ImageFilter.shader`
  and degrades to blur + tint only on non-Impeller backends, saying so.

## Note: the app's own glass shader is retained

- `shaders/liquid_glass.frag` and `lib/ui/liquid_glass.dart` (Sequetra's
  own shader-based glass) are kept as-is. The Dock no longer uses them —
  it now renders through `flutter_liquid_glasses` via
  `lib/ui/glass_adapter.dart` — but the theme center's glass proof card
  still does, so the files stay.
