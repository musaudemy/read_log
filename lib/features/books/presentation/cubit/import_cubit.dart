import 'package:equatable/equatable.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/fb2/fb2_document.dart';
import '../../domain/book_repository.dart';
import '../../domain/import_preview.dart';

part 'import_state.dart';

/// A seam over the OS file picker so the import flow is unit-testable: returns
/// the picked `.fb2` path, or `null` if the user cancelled. Production wires
/// [pickFb2File] (`file_picker`); tests inject a fake that returns a temp path /
/// `null` without a platform channel.
typedef PickFb2 = Future<String?> Function();

/// The default [PickFb2]: opens the OS picker filtered to `.fb2` and returns the
/// single picked path (or `null` on cancel). Lives here (not inline in the
/// cubit) so the cubit stays free of `file_picker` types under test.
Future<String?> pickFb2File() async {
  final result = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['fb2'],
    withData: false,
  );
  return result?.files.singleOrNull?.path;
}

/// Drives the **only** way to add a book (AC-R6 / CEO R-4): the FB2 import
/// funnel (design-spec A.5/A.7). There is no manual create surface anywhere.
///
/// Flow ([pickAndImport]):
///  1. pick an `.fb2` (cancel → back to idle, no error — TC-R5-IMP-005);
///  2. `previewImport` parses + hashes + dedupe-checks before any copy;
///  3. on a **duplicate** → [ImportDuplicate] (friendly, with the existing id);
///  4. on **missing metadata** → [ImportPromptMissing] (prompt ONLY the absent
///     fields — AC-R2); the UI then calls [submitMetadata];
///  5. otherwise commit straight away → [ImportDone].
///
/// A parse/read/DB failure maps to a friendly [ImportFailed] (no raw XML —
/// AC-PARSE-ROBUST); the library is never half-mutated.
class ImportCubit extends Cubit<ImportState> {
  ImportCubit(this._repository, {PickFb2 pick = pickFb2File})
      : _pick = pick,
        super(const ImportIdle());

  final BookRepository _repository;
  final PickFb2 _pick;

  /// The preview held between [pickAndImport] surfacing the prompt and
  /// [submitMetadata] committing — so commit reuses the exact parsed
  /// `pickedPath`/`totalChars`/`hash` (the hash is computed once).
  ImportPreview? _pending;

  /// Picks an `.fb2` and runs the preview step. See the class doc for the funnel.
  Future<void> pickAndImport() async {
    final pickedPath = await _pick();
    if (pickedPath == null) {
      // Cancelled — no-op back to idle (TC-R5-IMP-005).
      emit(const ImportIdle());
      return;
    }
    await importFromPath(pickedPath);
  }

  /// Runs the SAME import funnel ([pickAndImport]'s preview→prompt→commit) on an
  /// already-resolved [pickedPath] — the entry point for the Android `.fb2`
  /// intent-filter (AC-IMPORT-INTENT): when the OS opens the app *with* a file
  /// ("Open with → ReadLog"), the platform handler resolves the incoming URI to
  /// a readable path and calls this, so an inbound `.fb2` flows through the exact
  /// dedupe + missing-metadata path as an in-app pick. The device URI→path
  /// plumbing is wired in sp-r9 (see `Fb2IntentHandler`).
  Future<void> importFromPath(String pickedPath) async {
    emit(const ImportInProgress());
    final preview = await _repository.previewImport(pickedPath);
    await preview.when(
      onSuccess: (data) async {
        if (data.isDuplicate) {
          // AC-R3: already in the library — friendly, not an error.
          emit(ImportDuplicate(data.duplicateBookId!));
          return;
        }
        if (data.missing.isNotEmpty) {
          // AC-R2: prompt ONLY the absent fields; hold the preview for commit.
          _pending = data;
          emit(ImportPromptMissing(data));
          return;
        }
        // Complete metadata → commit straight away.
        await _commit(data, _metadataFrom(data, title: null, author: null));
      },
      onFailure: (failure) async {
        emit(ImportFailed(failure.message));
      },
    );
  }

  /// Completes a [ImportPromptMissing] prompt with the user-supplied [title] /
  /// [author] (only the missing ones are passed in non-null by the sheet) and
  /// commits. A no-op if there is no pending preview (defensive).
  Future<void> submitMetadata({String? title, String? author}) async {
    final pending = _pending;
    if (pending == null) return;
    emit(const ImportInProgress());
    final resolved = _metadataFrom(pending, title: title, author: author);
    await _commit(pending, resolved);
  }

  /// Resets to idle (e.g. the user dismissed the metadata sheet without saving).
  void reset() {
    _pending = null;
    emit(const ImportIdle());
  }

  Future<void> _commit(ImportPreview preview, BookMetadata resolved) async {
    final result = await _repository.commitImport(
      pickedPath: preview.pickedPath,
      resolved: resolved,
      totalChars: preview.totalChars,
      hash: preview.hash,
    );
    result.when(
      onSuccess: (id) {
        _pending = null;
        emit(ImportDone(id));
      },
      onFailure: (failure) => emit(ImportFailed(failure.message)),
    );
  }

  /// Merges the parsed metadata with the user-supplied overrides into the
  /// resolved [BookMetadata] commit consumes. A supplied value (sheet input)
  /// wins; otherwise the parsed value is used (title falls back to empty only if
  /// truly absent — but the sheet requires title, so that path won't commit a
  /// blank title in practice).
  BookMetadata _metadataFrom(
    ImportPreview preview, {
    required String? title,
    required String? author,
  }) {
    final meta = preview.metadata;
    return BookMetadata(
      title: title ?? meta.title ?? '',
      author: author ?? meta.author ?? '',
      seriesName: meta.seriesName,
      seriesIndex: meta.seriesIndex?.toString(),
    );
  }
}
