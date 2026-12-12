import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('corrupt days data is quarantined and shell still starts',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'seq.days.v1': 'not-json{{{',
    });
    await tester.pumpWidget(const XushiLabApp());
    await tester.pump(const Duration(milliseconds: 600));
    // Degraded, not bricked: shell is up, no startup-error page.
    expect(find.text('启动时遇到问题'), findsNothing);
    // No 序时 top bar in the iOS 27 shell; the tabs are up instead.
    expect(find.text('今天'), findsWidgets);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('seq.quarantine.v1.seq.days.v1'), contains('not-json{{{'));
    expect(tester.takeException(), isNull);
  });
}
