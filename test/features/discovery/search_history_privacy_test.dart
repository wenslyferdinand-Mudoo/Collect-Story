import 'package:collect_story/features/discovery/presentation/providers/search_history_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('legacy global search history must not hydrate another account',
      () async {
    SharedPreferences.setMockInitialValues({
      'search_history_v1': ['private account A search'],
    });
    final notifier = SearchHistoryNotifier(ownerId: 'account-b');
    addTearDown(notifier.dispose);
    expect(await notifier.ready, isTrue);
    expect(notifier.state, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getStringList('search_history_v1'),
      ['private account A search'],
    );
  });
  test(
      'scope to owner, including clear without touching other account or legacy',
      () async {
    SharedPreferences.setMockInitialValues({
      'search_history_v2:a': ['A'],
      'search_history_v2:b': ['B'],
      'search_history_v1': ['old'],
    });
    final a = SearchHistoryNotifier(ownerId: 'a');
    final b = SearchHistoryNotifier(ownerId: 'b');
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    expect(await a.ready, isTrue);
    expect(await b.ready, isTrue);
    expect(a.state, ['A']);
    expect(b.state, ['B']);
    expect(await a.clear(), isTrue);
    expect(a.state, isEmpty);
    expect(b.state, ['B']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('search_history_v2:b'), ['B']);
    expect(prefs.getStringList('search_history_v1'), ['old']);
  });
  test('clear/add queued before hydration preserve order, dedupe, remove',
      () async {
    SharedPreferences.setMockInitialValues({
      'search_history_v2:a': ['old'],
    });
    final a = SearchHistoryNotifier(ownerId: 'a');
    addTearDown(a.dispose);
    final results = await Future.wait([
      a.clear(),
      a.add(' New '),
      a.add('new'),
      a.add('Other'),
      a.remove('new'),
    ]);
    expect(results, everyElement(true));
    expect(a.state, ['Other']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('search_history_v2:a'), ['Other']);
  });
  test('no authenticated identity means no local query storage', () async {
    SharedPreferences.setMockInitialValues({});
    final n = SearchHistoryNotifier(ownerId: null);
    addTearDown(n.dispose);
    expect(await n.ready, isFalse);
    expect(await n.add('private'), isFalse);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });
  test('queued history request after account change cannot be persisted',
      () async {
    SharedPreferences.setMockInitialValues({
      'search_history_v2:a': ['first'],
    });
    var current = true;
    final a =
        SearchHistoryNotifier(ownerId: 'a', isCurrentOwner: () => current);
    addTearDown(a.dispose);
    final pending = a.add('late');
    current = false;
    expect(await pending, isFalse);
    expect(
      (await SharedPreferences.getInstance())
          .getStringList('search_history_v2:a'),
      ['first'],
    );
  });
}
