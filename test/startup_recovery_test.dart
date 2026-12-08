import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('corrupt days data offers reset and returns to the shell',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'seq.days.v1': 'not-json{{{',
    });
    await tester.pumpWidget(const XushiLabApp());
    await tester.pumpAndSettle();
    expect(find.text('启动时遇到问题'), findsOneWidget);
    expect(find.text('清除数据并重新开始'), findsOneWidget);
    await tester.tap(find.text('清除数据并重新开始'));
    await tester.pumpAndSettle();
    expect(find.text('清除全部本地数据？'), findsOneWidget);
    await tester.tap(find.text('清除并重新开始'));
    // The shell's ambient liquid background drifts continuously, so
    // pumpAndSettle would never settle; pump fixed frames instead.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('启动时遇到问题'), findsNothing);
    // Back on the shell: the brand bar is visible again.
    expect(find.text('序时'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
