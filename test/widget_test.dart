// Basic smoke test — verifies the PosApp widget tree can be found.
// The full app requires ProviderScope + DeepLinkService init, so we
// just confirm the core imports compile and the app constant is reachable.

import 'package:flutter_test/flutter_test.dart';
import 'package:intent_app/core/constants/app_constants.dart';

void main() {
  test('AppConstants smoke test', () {
    expect(AppConstants.kMaxPrintHistory, equals(200));
    expect(AppConstants.kMaxRetryCount, equals(3));
    expect(AppConstants.kRetryIntervalSec, equals(2));
    expect(AppConstants.kConnectionTimeoutSec, equals(5));
  });
}
