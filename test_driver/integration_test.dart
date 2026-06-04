// Driver entrypoint for the on-device integration test (TC-INT-001).
//
// Run on a connected Android emulator/device with:
//   flutter test integration_test/app_test.dart
// (the modern runner uses this driver implicitly; kept for `flutter drive`
// compatibility too).
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver();
