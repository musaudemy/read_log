// Deterministic id-generator seam for tests (test-specs §1.2 / §1.6 ID_SEQ).
//
// Replaces the production random UUID v4 generator with an assertable sequence
// `uuid-0001`, `uuid-0002`, … so the v2→v3 migration's UUID backfill is
// reproducible and exact (TC-R1-MIG-002/003 / TC-R1-ID-002).
import 'package:read_log/core/utils/id_generator.dart';

/// A deterministic [IdGenerator] producing `uuid-0001`, `uuid-0002`, … on each
/// call (zero-padded to 4 digits). Stateful — one instance per test.
class FakeIdGenerator {
  FakeIdGenerator({this.prefix = 'uuid-'});

  /// Prefix for each minted id.
  final String prefix;

  int _counter = 0;

  /// How many ids have been minted so far (for assertions).
  int get count => _counter;

  /// The [IdGenerator] function to inject into `AppDatabase`'s constructor.
  String next() {
    _counter++;
    return '$prefix${_counter.toString().padLeft(4, '0')}';
  }

  /// Convenience: the i-th (1-based) id this generator would mint, without
  /// consuming the sequence — for building expectations.
  String idAt(int oneBasedIndex) =>
      '$prefix${oneBasedIndex.toString().padLeft(4, '0')}';
}
