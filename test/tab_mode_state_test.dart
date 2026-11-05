import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/focus_page.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/tab_view.dart';

class _FocusServices extends Fake implements Services {
  _FocusServices(this.focus);
  @override
  final FocusRepo focus;
}

class _Page extends StatefulWidget {
  const _Page(this.id);
  final int id;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  final text = TextEditingController();
  final scroll = ScrollController();
  @override
  void dispose() {
    text.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
        controller: scroll,
        key: ValueKey('list-${widget.id}'),
        children: [
          TextField(key: ValueKey('input-${widget.id}'), controller: text),
          for (var i = 0; i < 20; i++)
            SizedBox(height: 80, child: Text('page ${widget.id} row $i')),
        ],
      );
}

void main() {
  testWidgets('fade mode still restores an expired focus session offscreen',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'seq.focus.session': jsonEncode({
        'phase': 0,
        'running': true,
        'endAtMs': DateTime.now()
            .subtract(const Duration(minutes: 1))
            .millisecondsSinceEpoch,
        'remainingMs': 0,
        'cycle': 0,
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final repo = FocusRepo(prefs)..load();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ServicesScope(
          services: _FocusServices(repo),
          child: const XushiTabView(
            index: 0,
            animation: XushiTabAnimation.fade,
            children: [SizedBox(), FocusPage(), SizedBox(), SizedBox()],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(repo.today.sessions, 1);
    expect(repo.today.minutes, 25);
    expect(repo.session, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    repo.dispose();
  });

  for (final initial in XushiTabAnimation.values) {
    testWidgets('page state survives switching from ${initial.name}',
        (tester) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final selected = ValueNotifier(0);
      final mode = ValueNotifier(initial);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        selected.dispose();
        mode.dispose();
      });
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AnimatedBuilder(
            animation: Listenable.merge([selected, mode]),
            builder: (_, __) => XushiTabView(
              index: selected.value,
              animation: mode.value,
              children: const [_Page(0), _Page(1)],
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('input-0')), 'draft');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.drag(
          find.byKey(const ValueKey('list-0')), const Offset(0, -300));
      await tester.pumpAndSettle();
      final before = tester
          .widget<ListView>(find.byKey(const ValueKey('list-0')))
          .controller!
          .offset;
      expect(before, greaterThan(100));
      selected.value = 1;
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('input-1')), 'other');
      FocusManager.instance.primaryFocus?.unfocus();
      selected.value = 0;
      await tester.pumpAndSettle();
      mode.value = initial == XushiTabAnimation.fade
          ? XushiTabAnimation.slide
          : XushiTabAnimation.fade;
      await tester.pumpAndSettle();
      final after = tester
          .widget<ListView>(find.byKey(const ValueKey('list-0')))
          .controller!
          .offset;
      expect(after, closeTo(before, .01));
      await tester.drag(
          find.byKey(const ValueKey('list-0')), const Offset(0, 600));
      await tester.pumpAndSettle();
      final field =
          tester.widget<TextField>(find.byKey(const ValueKey('input-0')));
      expect(field.controller!.text, 'draft');
      selected.value = 1;
      await tester.pumpAndSettle();
      final other =
          tester.widget<TextField>(find.byKey(const ValueKey('input-1')));
      expect(other.controller!.text, 'other');
      expect(tester.takeException(), isNull);
    });
  }
}
