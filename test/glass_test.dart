import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/liquid_glass.dart';

/// The glass system must never fail silently: at the Ultra level the
/// shared program resolves to ready, or to failed *with a recorded
/// reason* and an active, reported fallback.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ultra glass resolves its program state with diagnostics',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: LiquidGlassSurface(
          level: XushiGlassLevel.ultra,
          borderRadius: BorderRadius.all(Radius.circular(24)),
          child: SizedBox(width: 200, height: 80),
        ),
      ),
    ));
    // Let the async asset load settle in real time.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump(const Duration(milliseconds: 100));
    final d = GlassDiagnostics.instance;
    expect(d.programState, isNot(GlassProgramState.idle));
    expect(d.programState, isNot(GlassProgramState.loading),
        reason: 'program load must resolve, not hang silently');
    if (d.programState == GlassProgramState.failed) {
      expect(d.failureReason, isNotNull,
          reason: 'a failed shader must record why');
      expect(d.fallbackActive, isTrue,
          reason: 'fallback must be reported while the shader is down');
    } else {
      expect(d.programState, GlassProgramState.ready);
    }
    // The invariant that matters on every engine: a fallback is never
    // silent. If we are not showing the real shader (e.g. this test
    // engine has no Impeller, so ImageFilter.shader is rejected), the
    // diagnostics must say so, with a reason.
    if (d.fallbackActive) {
      expect(d.fallbackReason, isNotNull,
          reason: 'an active fallback must carry a recorded reason');
    }
  });
}
