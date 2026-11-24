import 'package:flutter/material.dart';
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
    // The Dock's glass is now the own pill + chassis, not the
    // retired package surfaces: the pill mounts when the level leaves
    // none and unmounts when it returns, while the highlight lens
    // stays mounted only at level none. The raised lens is built
    // only while lift > 0, so a press is needed to see it.
    expect(find.byType(DockGlassPill), findsNothing);
    expect(find.byType(DockChassis), findsNothing);
    expect(find.byType(XushiLensHighlight), findsOneWidget);
    level.value = XushiGlassLevel.ultra;
    await tester.pump();
    expect(find.byType(DockGlassPill), findsOneWidget);
    expect(find.byType(DockChassis), findsOneWidget);
    expect(find.byType(XushiLensHighlight), findsNothing);
    expect(find.byKey(const ValueKey('dock-lens')), findsNothing,
        reason: 'lift = 0 at rest: no raised lens is built');
    final dock = tester.getRect(find.byType(NavigationDock));
    final gesture =
        await tester.startGesture(Offset(dock.left + 150, dock.center.dy));
    // One frame first: the lift ticker anchors its start time to the
    // next frame after the down event, so a single timed pump would
    // leave lift at 0 (CI #124). The timed pump below then advances it.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('dock-lens')), findsOneWidget);
    await gesture.cancel();
    await tester.pumpAndSettle();
    level.value = XushiGlassLevel.none;
    await tester.pump();
    expect(find.byType(DockGlassPill), findsNothing);
    expect(find.byType(DockChassis), findsNothing);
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

