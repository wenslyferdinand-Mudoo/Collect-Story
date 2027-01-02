import 'package:collect_story/core/constants/env_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release needs explicit valid HTTPS origin', () {
    for (final value in [
      '',
      'http://localhost:8000',
      'http://api.example.invalid',
      'https://user:password@api.example.invalid',
      'https://api.example.invalid/path',
      'https://api.example.invalid?x=1',
      'https://api.example.invalid#fragment',
      'https://api.example.invalid:99999',
      'javascript:alert(1)',
    ]) {
      expect(
          EnvConfig.resolveBackendOrigin(configured: value, debugMode: false),
          isNull,
          reason: value,);
    }
    expect(
      EnvConfig.resolveBackendOrigin(
              configured: 'https://api.example.invalid/', debugMode: false,)
          ?.origin,
      'https://api.example.invalid',
    );
  });
  test(
      'debug permits only local cleartext and preserves emulator or physical routing',
      () {
    const url = 'http://localhost:8000';
    expect(
        EnvConfig.resolveBackendOrigin(
                configured: url, debugMode: true, android: true,)
            ?.origin,
        'http://10.0.2.2:8000',);
    expect(
        EnvConfig.resolveBackendOrigin(
                configured: url,
                debugMode: true,
                android: true,
                physicalDevice: true,)
            ?.origin,
        url,);
    expect(
        EnvConfig.resolveBackendOrigin(configured: url, debugMode: true)
            ?.origin,
        url,);
    expect(
        EnvConfig.resolveBackendOrigin(
            configured: 'http://remote.example.invalid', debugMode: true,),
        isNull,);
    expect(
        EnvConfig.resolveBackendOrigin(
                configured: 'https://remote.example.invalid', debugMode: true,)
            ?.origin,
        'https://remote.example.invalid',);
  });
}
