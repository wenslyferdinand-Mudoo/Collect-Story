import 'package:collect_story/core/utils/profile_photo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only valid HTTPS profile photo URLs are eligible for display', () {
    for (final value in [
      null,
      '',
      'http://example.invalid/p',
      'javascript:alert(1)',
      'https://user@example.invalid/p',
      'https://example.invalid:99999/p',
      'https://example.invalid/\nphoto',
    ]) {
      expect(safeProfilePhotoUrl(value), isNull);
    }
    expect(safeProfilePhotoUrl(' https://synthetic.invalid/avatar.png '),
        'https://synthetic.invalid/avatar.png',);
  });
}
