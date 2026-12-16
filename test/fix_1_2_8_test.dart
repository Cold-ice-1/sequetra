import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/design_tokens.dart';
void main() {
  test('1.2.8 design tokens within spec', () {
    expect(DesignTokens.pageTitleSize, inInclusiveRange(32, 34));
    expect(DesignTokens.sectionTitleSize, inInclusiveRange(18, 20));
    expect(DesignTokens.bodySize, inInclusiveRange(15, 16));
    expect(DesignTokens.captionSize, inInclusiveRange(12, 14));
    expect(DesignTokens.pageMargin, 16);
    expect(DesignTokens.moduleGap, inInclusiveRange(16, 24));
    expect(DesignTokens.cardRadius, inInclusiveRange(20, 24));
    expect(DesignTokens.buttonHeight, inInclusiveRange(44, 48));
    expect(DesignTokens.primaryButtonHeight, inInclusiveRange(48, 52));
    expect(DesignTokens.minTouch, 48);
    expect(DesignTokens.dockHeight, inInclusiveRange(60, 64));
    expect(DesignTokens.segmentedHeight, inInclusiveRange(36, 40));
    expect(LayoutTokens.timerStrokeWidth, lessThan(12));
  });
}
