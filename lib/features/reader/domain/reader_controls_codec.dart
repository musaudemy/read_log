import 'reader_action.dart';
import 'reader_controls_config.dart';

/// The flat storage fields for the `ReaderControls` single-row table — the
/// scalar columns plus the two tap maps as a **compact CSV of action tokens**. A
/// plain value object (no Drift import) so the codec stays pure and `domain`
/// never sees a `Companion` (mirrors `ReaderSettingsFields`); the data layer
/// turns this into the Drift companion.
///
/// Every field is **nullable** so a freshly-read row (or a tampered/partial
/// blob) decodes defensively — a missing/`null`/malformed field falls back to
/// the [ReaderControlsConfig.defaults] value for that field rather than throwing.
class ReaderControlsFields {
  const ReaderControlsFields({
    this.volumeKeysEnabled,
    this.volumeUpAction,
    this.volumeDownAction,
    this.tapGridColumns,
    this.tapGridRows,
    this.tapSingleMap,
    this.tapDoubleMap,
    this.brightness,
  });

  /// Master volume-keys flag (`null` → default `true`).
  final bool? volumeKeysEnabled;

  /// Volume-up action token (`null`/unknown → default `scrollUp`).
  final String? volumeUpAction;

  /// Volume-down action token (`null`/unknown → default `scrollDown`).
  final String? volumeDownAction;

  /// The persisted grid width — stored so a stale map (cols/rows mismatch) is
  /// detectable on decode (`null` → default 10).
  final int? tapGridColumns;

  /// The persisted grid height (`null` → default 9).
  final int? tapGridRows;

  /// The single-tap map as a comma-separated list of action tokens (one per
  /// cell, row-major). `null`/empty/wrong-length → the default map for the dims.
  final String? tapSingleMap;

  /// The double-tap map as a comma-separated list of action tokens.
  final String? tapDoubleMap;

  /// The persisted brightness (`null` → default 1.0; clamped by the config).
  final double? brightness;
}

/// Translates between [ReaderControlsConfig] and the flat [ReaderControlsFields]
/// storage shape (Epic A / ADR-A2). The **single home** of the controls
/// persistence mapping — mirrors `ReaderSettingsCodec`'s "decode anything
/// unknown/malformed to a safe default" discipline:
///
///  * **scalars** — `volumeKeysEnabled` / `brightness` round-trip; a `null`
///    falls back to the [ReaderControlsConfig.defaults] value. The two volume
///    action tokens decode via [ReaderAction.fromStorage] (unknown → `none`).
///  * **tap maps** — each is a CSV of [ReaderAction] tokens. On decode:
///    - a `null` / empty / structurally-junk map → the **default map** for the
///      effective dims (TC-A-CODEC-002/004);
///    - a map whose token count ≠ the effective `cols * rows` → reset to the
///      default map (no silent truncate/pad that would mis-index cells —
///      TC-A-CODEC-002);
///    - a length-correct map with **one** unknown token → that single cell
///      becomes `none`, the rest keep their actions (cell-level forward-compat —
///      TC-A-CODEC-005).
///  * **grid-dim self-describe** — the stored `cols`/`rows` are part of the
///    blob, so a runtime expecting different dims detects a stale map and resets
///    it to the new-dimension default (TC-A-CODEC-003). [decode] takes the
///    expected dims (defaulting to the spec 10×9); the stored dims only "win"
///    when they match the expected ones.
abstract final class ReaderControlsCodec {
  const ReaderControlsCodec._();

  /// The CSV separator for the tap-map token lists.
  static const String _sep = ',';

  /// Encodes [config] into the flat storage fields. The two maps are written as
  /// CSV of each cell's action token; scalars map straight across.
  static ReaderControlsFields encode(ReaderControlsConfig config) =>
      ReaderControlsFields(
        volumeKeysEnabled: config.volumeKeysEnabled,
        volumeUpAction: config.volumeUpAction.toStorage(),
        volumeDownAction: config.volumeDownAction.toStorage(),
        tapGridColumns: config.tapGridColumns,
        tapGridRows: config.tapGridRows,
        tapSingleMap: _encodeMap(config.tapSingleActions),
        tapDoubleMap: _encodeMap(config.tapDoubleActions),
        brightness: config.brightness,
      );

  /// Decodes [fields] into a [ReaderControlsConfig] under the runtime's expected
  /// grid dims ([expectedColumns]×[expectedRows], default the spec 10×9). Any
  /// `null`/malformed/stale piece falls back to the corresponding
  /// [ReaderControlsConfig.defaults] value — never throws.
  static ReaderControlsConfig decode(
    ReaderControlsFields? fields, {
    int expectedColumns = ReaderControlsConfig.defaultColumns,
    int expectedRows = ReaderControlsConfig.defaultRows,
  }) {
    final defaults = ReaderControlsConfig.defaults();
    if (fields == null) {
      return expectedColumns == ReaderControlsConfig.defaultColumns &&
              expectedRows == ReaderControlsConfig.defaultRows
          ? defaults
          : _defaultsForDims(expectedColumns, expectedRows, defaults);
    }

    // The grid dims the stored map is valid for: the persisted dims only count
    // when they match what the runtime expects — otherwise the map is stale and
    // is rebuilt at the expected dims (grid-dim self-describe, TC-A-CODEC-003).
    final storedCols = fields.tapGridColumns;
    final storedRows = fields.tapGridRows;
    final dimsMatch =
        storedCols == expectedColumns && storedRows == expectedRows;

    final single = _decodeMap(
      dimsMatch ? fields.tapSingleMap : null,
      expectedColumns,
      expectedRows,
      isDouble: false,
    );
    final double = _decodeMap(
      dimsMatch ? fields.tapDoubleMap : null,
      expectedColumns,
      expectedRows,
      isDouble: true,
    );

    return ReaderControlsConfig(
      volumeKeysEnabled: fields.volumeKeysEnabled ?? defaults.volumeKeysEnabled,
      volumeUpAction: _decodeAction(
        fields.volumeUpAction,
        defaults.volumeUpAction,
      ),
      volumeDownAction: _decodeAction(
        fields.volumeDownAction,
        defaults.volumeDownAction,
      ),
      tapGridColumns: expectedColumns,
      tapGridRows: expectedRows,
      tapSingleActions: single,
      tapDoubleActions: double,
      // A null/out-of-range brightness clamps to the [brightnessMin..Max] range
      // inside the config; null falls back to the default (1.0).
      brightness: fields.brightness ?? defaults.brightness,
    );
  }

  // ---- maps -----------------------------------------------------------------

  /// Joins a row-major action list into the stored CSV of tokens.
  static String _encodeMap(List<ReaderAction> actions) =>
      actions.map((a) => a.toStorage()).join(_sep);

  /// Decodes a stored map CSV into a length-`cols*rows` action list. A
  /// `null`/empty/wrong-length CSV resets to the **default map** for the dims;
  /// a length-correct CSV decodes element-for-element (one unknown token → that
  /// cell `none`).
  static List<ReaderAction> _decodeMap(
    String? csv,
    int cols,
    int rows, {
    required bool isDouble,
  }) {
    final expectedLength = cols * rows;
    if (csv == null || csv.isEmpty) {
      return _defaultMap(cols, rows, isDouble: isDouble);
    }
    final tokens = csv.split(_sep);
    if (tokens.length != expectedLength) {
      // A length mismatch (stale / truncated / padded) resets the whole map
      // rather than mis-assigning actions to cells (TC-A-CODEC-002).
      return _defaultMap(cols, rows, isDouble: isDouble);
    }
    return List<ReaderAction>.generate(
      expectedLength,
      (i) => ReaderAction.fromStorage(tokens[i]),
      growable: false,
    );
  }

  static List<ReaderAction> _defaultMap(
    int cols,
    int rows, {
    required bool isDouble,
  }) =>
      isDouble
          ? ReaderControlsConfig.defaultDoubleMap(cols, rows)
          : ReaderControlsConfig.defaultSingleMap(cols, rows);

  // ---- scalars --------------------------------------------------------------

  /// Decodes an action token, falling back to [fallback] when the token is
  /// `null`. (An unknown non-null token decodes to `none` via [ReaderAction.
  /// fromStorage]; a missing column uses the spec default for that field.)
  static ReaderAction _decodeAction(String? token, ReaderAction fallback) =>
      token == null ? fallback : ReaderAction.fromStorage(token);

  /// A defaults config rebuilt for non-standard dims (used only when the runtime
  /// expects a grid other than the spec 10×9 — keeps the map lengths correct).
  static ReaderControlsConfig _defaultsForDims(
    int cols,
    int rows,
    ReaderControlsConfig defaults,
  ) =>
      defaults.copyWith(
        tapGridColumns: cols,
        tapGridRows: rows,
        tapSingleActions: ReaderControlsConfig.defaultSingleMap(cols, rows),
        tapDoubleActions: ReaderControlsConfig.defaultDoubleMap(cols, rows),
      );
}
