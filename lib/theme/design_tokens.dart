/// Shared logical-pixel layout values for module pages. Colors and typography
/// continue to come from ThemeData so all existing theme settings still apply.
abstract final class LayoutTokens {
  static const pageInset = 20.0;
  static const pageTopInset = 8.0;
  static const pageBottomInset = 24.0;

  /// Bottom clearance a scrolling module page reserves so its last item
  /// can scroll fully above the floating Dock (Dock height 64 + 28 gap).
  /// The shell no longer reserves this inset: content slides under the
  /// floating Dock, and the clearance lives in the scrollable instead
  /// (see ModulePage).
  static const floatingDockClearance = 92.0;
  static const pageContentMaxWidth = 720.0;

  static const compactGap = 6.0;
  static const relatedGap = 12.0;
  static const actionGap = 16.0;
  static const sectionGap = 24.0;
  static const controlMinHeight = 52.0;
  static const headingInlineMinWidth = 320.0;
  static const headingInlineMaxTextSize = 40.0;

  static const emptyStateMaxWidth = 360.0;
  static const emptyStateVerticalInset = 36.0;
  static const emptyStateIconSize = 40.0;

  static const cardRadius = 20.0;
  static const cardInset = 16.0;
  static const featuredCardRadius = 24.0;
  static const featuredCardInset = 20.0;
  static const wideMetricMinWidth = 480.0;

  static const timerDiameter = 280.0;
  static const timerStrokeWidth = 8.0;
}
