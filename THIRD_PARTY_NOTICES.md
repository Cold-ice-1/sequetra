# Third-Party Notices

This file records the open-source components used by Sequetra and their
licenses, as required by their license terms.

## fluid_glass 0.6.0

- Source: https://pub.dev/packages/fluid_glass
- Repository: https://github.com/TIANLI0/FluidGlass
- License: Apache License 2.0 — verified against the LICENSE file
  shipped in version 0.6.0 (Copyright 2025 Kyant, Copyright 2026
  Tianli).
- Used by: `lib/ui/navigation_dock.dart`, `lib/shell.dart`,
  `lib/main.dart` (the navigation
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

## cupertino_icons 1.0.9

- Source: https://pub.dev/packages/cupertino_icons
- License: MIT (Copyright (c) 2016 Vladimir Kharlampidi) — verified
  against the LICENSE file shipped in version 1.0.9.
- Used by: the whole UI (`CupertinoIcons` glyphs, SF Symbols style).

## flutter_local_notifications 19.5.0

- Source: https://pub.dev/packages/flutter_local_notifications
- License: BSD 3-Clause (Copyright 2018 Michael Bui) — verified
  against the LICENSE file shipped in version 19.5.0.
- Used by: `lib/data/notifications.dart` (focus-complete and
  schedule reminders).

## timezone 0.10.1

- Source: https://pub.dev/packages/timezone
- License: BSD 3-Clause (Copyright (c) 2014, timezone project
  authors) — verified against the LICENSE file shipped in
  version 0.10.1.
- Used by: `lib/data/notifications.dart` (`TZDateTime` scheduling).
