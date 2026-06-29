/// UI-level constants shared across screens.
///
/// Centralizing these values prevents the recurring "BOTTOM OVERFLOWED" bug
/// that happens when individual screens forget to leave enough room above the
/// floating glass bottom navigation bar.
library;

/// Vertical space (logical px) reserved at the bottom of every scroll view
/// inside the [MainShellScreen] so the floating glass bottom-nav (~80 px tall
/// + 16 px outer padding + safe area) never covers the last row of content.
///
/// Use as the height of a trailing `SizedBox` inside [SingleChildScrollView],
/// `ListView.padding`, or `SliverToBoxAdapter`. Example:
/// ```dart
/// const SliverToBoxAdapter(child: SizedBox(height: kBottomNavSpace)),
/// ```
const double kBottomNavSpace = 110;

/// Standard horizontal padding for primary screen content.
const double kScreenHPadding = 16;

/// Standard vertical spacing between sections.
const double kSectionVSpacing = 24;
