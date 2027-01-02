import 'package:flutter_test/flutter_test.dart';
import 'package:collect_story/data/models/collection_item_model.dart';

void main() {
  group('CollectionItemModel serialization', () {
    test('never serializes client-controlled XP or quiz reward fields', () {
      const item = CollectionItemModel(
        id: 'movie_42',
        userId: 'alice',
        contentId: '42',
        contentType: 'movie',
        xpEarned: 999999,
        quizCompleted: true,
        quizScore: 100,
        source: 'client',
        rewatchCount: 1,
        rewatchPendingIndex: 1,
      );

      final json = item.toJson();
      final firestore = item.toFirestore();

      for (final payload in [json, firestore]) {
        expect(payload.containsKey('xpEarned'), isFalse);
        expect(payload.containsKey('quizCompleted'), isFalse);
        expect(payload.containsKey('quizScore'), isFalse);
        expect(payload.containsKey('source'), isFalse);
        expect(payload.containsKey('rewatchPendingIndex'), isFalse);
      }
      expect(item.toCacheJson()['rewatchPendingIndex'], 1);
      expect(CollectionItemModel.fromJson(item.toCacheJson()).hasPendingRewatch, isTrue);
    });
  });
}
