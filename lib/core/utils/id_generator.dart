import 'package:uuid/uuid.dart';

/// The app-wide **id-generator seam** (ADR-7): a `String Function()` that mints
/// a fresh, client-side **UUID v4** identity for a row.
///
/// This mirrors the existing injected `DateTime Function() clock` seam: production
/// wires [uuidV4] (a real random v4 generator) and tests inject a deterministic
/// sequence (`uuid-0001`, `uuid-0002`, …) so backfilled / newly-minted ids are
/// assertable.
///
/// The seam exists because UUID identity is needed *now* (painful to retrofit
/// once a backend/sync lands), but the v2→v3 migration that backfills UUIDs runs
/// **before** `getIt` is configured, so the generator is wired into
/// `AppDatabase`'s constructor rather than resolved from the locator (C2 / L4).
typedef IdGenerator = String Function();

/// A single reusable [Uuid] instance (its internal CSPRNG is created once).
const Uuid _uuid = Uuid();

/// The production [IdGenerator]: a cryptographically-random **UUID v4** string in
/// the canonical 36-char `8-4-4-4-12` lowercase-hex form.
String uuidV4() => _uuid.v4();
