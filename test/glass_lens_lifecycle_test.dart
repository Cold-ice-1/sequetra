import 'package:flutter/material.dart';
import 'package:flutter_liquid_glasses/flutter_liquid_glasses.dart'
    show GlassSurface;
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/glass_adapter.dart';
import 'package:xushi/ui/liquid_glass.dart';
import 'package:xushi/ui/navigation_dock.dart';

void main() {
  testWidgets('lens registers and unregisters when glass level changes',
      (tester) async {
    final level = ValueNotifier(XushiGlassLevel.none);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      level.dispose();
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 120,
            height: 56,
            child: ValueListenableBuilder<XushiGlassLevel>(
              valueListenable: level,
              builder: (context, value, _) => LiquidGlassLens(
                level: value,
                borderRadius: BorderRadius.circular(24),
                tint: Colors.blue,
                highlightX: .5,
                highlightStrength: .6,
              ),
            ),
          ),
        ),
      ),
    ));
    expect(GlassProgram.ultraSurfaces, 0);
    expect(GlassProgram.state.value, GlassProgramState.idle);
    expect(GlassDiagnostics.instance.fallbackActive, isFalse);

    level.value = XushiGlassLevel.ultra;
    await tester.pump();
    expect(GlassProgram.ultraSurfaces, 1);
    expect(GlassProgram.state.value, isNot(GlassProgramState.idle));
    if (GlassProgram.state.value != GlassProgramState.ready ||
        GlassProgram.usageFailed) {
      expect(GlassDiagnostics.instance.fallbackActive, isTrue);
      expect(GlassDiagnostics.instance.fallbackReason, isNotEmpty);
    }

    level.value = XushiGlassLevel.standard;
    await tester.pump();
    expect(GlassProgram.ultraSurfaces, 0);
    expect(GlassDiagnostics.instance.fallbackActive, isFalse);

    level.value = XushiGlassLevel.ultra;
    await tester.pump();
    expect(GlassProgram.ultraSurfaces, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(GlassProgram.ultraSurfaces, 0);
    expect(GlassDiagnostics.instance.fallbackActive, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a mounted dock surface follows live glass level changes',
      (tester) async {
    final level = ValueNotifier(XushiGlassLevel.none);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      level.dispose();
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<XushiGlassLevel>(
          valueListenable: level,
          builder: (context, value, _) => NavigationDock(
            items: const [
              DockItem(Icons.looks_one, 'One'),
              DockItem(Icons.looks_two, 'Two'),
              DockItem(Icons.looks_3, 'Three'),
              DockItem(Icons.looks_4, 'Four'),
            ],
            selectedIndex: 0,
            onSelect: (_) {},
            glassLevel: value,
          ),
        ),
      ),
    ));
    // The Dock's glass is now two package surfaces
    // (flutter_liquid_glasses), not the retired shader lens: the body
    // surface and the lens mount when the level leaves none and unmount
    // when it returns, while the lens highlight stays mounted only at
    // level none.
    expect(find.byType(GlassSurface), findsNothing);
    expect(find.byType(XushiLensHighlight), findsOneWidget);
    level.value = XushiGlassLevel.ultra;
    await tester.pump();
    expect(find.byType(GlassSurface), findsNWidgets(2));
    expect(find.byType(XushiLensHighlight), findsNothing);
    level.value = XushiGlassLevel.none;
    await tester.pump();
    expect(find.byType(GlassSurface), findsNothing);
    expect(find.byType(XushiLensHighlight), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one changing lens cannot unregister a sibling', (tester) async {
    final first = ValueNotifier(XushiGlassLevel.ultra);
    final second = ValueNotifier(XushiGlassLevel.ultra);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      first.dispose();
      second.dispose();
    });
    Widget lens(ValueNotifier<XushiGlassLevel> level) =>
        ValueListenableBuilder<XushiGlassLevel>(
          valueListenable: level,
          builder: (context, value, _) => SizedBox(
            width: 100,
            height: 50,
            child: LiquidGlassLens(
              level: value,
              borderRadius: BorderRadius.circular(24),
              tint: Colors.blue,
              highlightX: .5,
              highlightStrength: .6,
            ),
          ),
        );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Row(children: [lens(first), lens(second)])),
    ));
    expect(GlassProgram.ultraSurfaces, 2);
    first.value = XushiGlassLevel.none;
    await tester.pump();
    expect(GlassProgram.ultraSurfaces, 1);
    first.value = XushiGlassLevel.standard;
    await tester.pump();
    expect(GlassProgram.ultraSurfaces, 1);
    second.value = XushiGlassLevel.none;
    await tester.pump();
    expect(GlassProgram.ultraSurfaces, 0);
    expect(GlassDiagnostics.instance.fallbackActive, isFalse);
    first.value = XushiGlassLevel.ultra;
    await tester.pump();
    expect(GlassProgram.ultraSurfaces, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(GlassProgram.ultraSurfaces, 0);
    expect(tester.takeException(), isNull);
  });
}
