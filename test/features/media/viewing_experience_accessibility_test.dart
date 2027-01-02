import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/features/media/presentation/models/media_details_model.dart';
import 'package:collect_story/features/media/presentation/widgets/viewing_experience_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const _entry = ViewingHistoryEntryModel(
  id: 'synthetic-entry',
  contentId: '42',
  contentType: 'movie',
  title: 'Titre QA',
  personalNote: 'Souvenir',
);

Future<void> _open(
  WidgetTester tester, {
  required ValueChanged<ViewingHistoryEntryModel?> onResult,
  ViewingHistoryEntryModel? existing,
  double width = 320,
  double scale = 2,
  bool light = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 700);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async => onResult(
                await showModalBottomSheet<ViewingHistoryEntryModel>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => ViewingExperienceModal(
                    contentId: '42',
                    contentType: 'movie',
                    title: 'Titre QA',
                    existingEntry: existing,
                  ),
                ),
              ),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Ouvrir'));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('Enregistrer'),
    250,
    scrollable: find
        .descendant(
          of: find.byType(ViewingExperienceModal),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.tap(find.text('Enregistrer'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async => initializeDateFormatting('fr_FR'));
  testWidgets('compact at 300dp and text 2x has no overflowing rating controls',
      (tester) async {
    await _open(tester, width: 300, onResult: (_) {});
    await tester.scrollUntilVisible(
      find.text('Impact sur ta vie'),
      250,
      scrollable: find
          .descendant(
            of: find.byType(ViewingExperienceModal),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing absent date and impact preserves both absent',
      (tester) async {
    ViewingHistoryEntryModel? result;
    await _open(
      tester,
      existing: _entry,
      width: 390,
      scale: 1,
      onResult: (r) => result = r,
    );
    await _save(tester);
    expect(result, isNotNull);
    expect(result!.viewingDate, isNull);
    expect(result!.impactScore, isNull);
    expect(result!.personalNote, 'Souvenir');
  });

  testWidgets('editing an old free-form period preserves it unless changed',
      (tester) async {
    ViewingHistoryEntryModel? result;
    await _open(
      tester,
      existing: _entry.copyWith(viewingDate: 'Vacances 2012', impactScore: 70),
      width: 390,
      scale: 1,
      onResult: (r) => result = r,
    );
    await _save(tester);
    expect(result!.viewingDate, 'Vacances 2012');
    expect(result!.impactScore, 70);
  });
  testWidgets('cancel date picker does not replace the selected period',
      (tester) async {
    ViewingHistoryEntryModel? result;
    await _open(
      tester,
      existing: _entry.copyWith(viewingDate: 'adolescence'),
      width: 390,
      scale: 1,
      light: true,
      onResult: (r) => result = r,
    );
    await tester.tap(find.text('Date exacte'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    await _save(tester);
    expect(result!.viewingDate, 'adolescence');
  });

  testWidgets(
      'legacy exact date outside picker bounds does not crash or change',
      (tester) async {
    ViewingHistoryEntryModel? result;
    await _open(
      tester,
      existing: _entry.copyWith(viewingDate: '1940-01-02'),
      width: 390,
      scale: 1,
      onResult: (r) => result = r,
    );
    await tester.tap(find.text('Date exacte'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    await _save(tester);
    expect(result!.viewingDate, '1940-01-02');
    expect(tester.takeException(), isNull);
  });

  testWidgets('deliberate rating and date changes work on compact light theme',
      (tester) async {
    ViewingHistoryEntryModel? result;
    await _open(
      tester,
      existing: _entry,
      width: 320,
      scale: 2,
      light: true,
      onResult: (r) => result = r,
    );
    await tester.ensureVisible(find.text('Enfance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enfance'));
    await tester.pumpAndSettle();
    final scrollable = find
        .descendant(
          of: find.byType(ViewingExperienceModal),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byTooltip('8 sur 10'),
      250,
      scrollable: scrollable,
    );
    final rating = tester.getSize(find.byTooltip('8 sur 10'));
    expect(rating.width, greaterThanOrEqualTo(48));
    expect(rating.height, greaterThanOrEqualTo(48));
    await tester.tap(find.byTooltip('8 sur 10'));
    await tester.pumpAndSettle();
    await _save(tester);
    expect(result!.viewingDate, 'childhood');
    expect(result!.score, 8);
    expect(result!.impactScore, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard inset keeps note writable and save accessible',
      (tester) async {
    ViewingHistoryEntryModel? result;
    await _open(
      tester,
      existing: _entry,
      width: 320,
      scale: 2,
      onResult: (r) => result = r,
    );
    final scrollable = find
        .descendant(
          of: find.byType(ViewingExperienceModal),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byType(TextField),
      250,
      scrollable: scrollable,
    );
    await tester.enterText(find.byType(TextField), 'Un nouveau souvenir');
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await _save(tester);
    expect(result!.personalNote, 'Un nouveau souvenir');
  });
}
