# Third-Party Notices

This file records the open-source components used by Sequetra and their
licenses, as required by their license terms.

## flutter_liquid_glasses 0.1.3

- Source: https://pub.dev/packages/flutter_liquid_glasses
- Repository: https://github.com/losewayy/flutter_liquid_glasses
- License: Apache License 2.0 (https://pub.dev/packages/flutter_liquid_glasses/license)
  — verified against the LICENSE file shipped in version 0.1.3.
- Used by: `lib/ui/glass_adapter.dart` (hero GlassCards and the glass
  lab verification page; not the navigation Dock). The package bundles its own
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

## fluid_glass 0.6.0

- Source: https://pub.dev/packages/fluid_glass
- Repository: https://github.com/TIANLI0/FluidGlass
- License: Apache License 2.0 — verified against the LICENSE file
  shipped in version 0.6.0 (Copyright 2025 Kyant, Copyright 2026
  Tianli).
- Used by: `lib/ui/navigation_dock.dart`, `lib/shell.dart`,
  `lib/pages/theme_center.dart` and `lib/main.dart` (the navigation
  Dock's liquid-glass panel and selection pill, built on its
  DrawBackdrop/BackdropLayer primitives). Pinned exactly at 0.6.0.
- NOTICE (verbatim, as shipped in the package):

  > FluidGlass
  > Copyright 2026 Tianli
  >
  > This product includes software developed by Kyant
  > (https://github.com/Kyant0).
  >
  > Portions of this software are derived from:
  >
  >   AndroidLiquidGlass ("backdrop")
  >   https://github.com/Kyant0/AndroidLiquidGlass
  >   Copyright 2025 Kyant
  >   Licensed under the Apache License, Version 2.0
  >
  >   Shapes
  >   https://github.com/Kyant0/Shapes
  >   Copyright 2025 Kyant
  >   Licensed under the Apache License, Version 2.0
  >
  > The soft component family (lib/src/soft and the soft_* shaders) is derived
  > from:
  >
  >   coui17
  >   https://github.com/Costben/coui17
  >   Copyright 2025-2026, compose-coui-ui contributors
  >   Licensed under the Apache License, Version 2.0
  >
  >   which is a fork of COUI
  >   https://github.com/suqi8/coui
  >   Copyright the COUI contributors
  >   Licensed under the Apache License, Version 2.0
  >
  >   which is in turn a fork of Miuix
  >   https://github.com/compose-miuix-ui/miuix
  >   Copyright YuKongA and the compose-miuix-ui contributors
  >   Licensed under the Apache License, Version 2.0
  >
  > Those sources were translated from Kotlin/Compose to Dart/Flutter and modified
  > to suit Flutter's rendering pipeline. THIRD_PARTY_NOTICES.md lists which files
  > derive from which originals and what had to change.
  >
  > The wallpaper and signed-distance-field images under example/assets are taken
  > unmodified from AndroidLiquidGlass.

- Transitive dependencies introduced by fluid_glass: `material_ui`
  and `cupertino_ui` (both BSD 3-Clause, Copyright 2013 The Flutter
  Authors, verified against the LICENSE files shipped in the
  resolved versions).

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
  it now renders through `fluid_glass` DrawBackdrop primitives — but
  the theme center's glass proof card still does, so the files stay.
  The failed Dock shaders (`shaders/dock_glass.frag`,
  `shaders/dock_lens_content.frag`) are removed.
