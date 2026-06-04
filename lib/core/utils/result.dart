import 'failures.dart';

/// A minimal, non-optional `Result<T>` for the write/form paths.
///
/// Per the Eng review, write and form operations return a [Result] instead of
/// throwing, so no raw, stringified Drift internals reach the UI: a caller
/// always gets either a [Success] with data or a [ResultFailure] carrying a
/// named [Failure]. Pure read streams stay as plain Drift `Stream`s — `Result`
/// is for the imperative write/form surface only.
sealed class Result<T> {
  const Result();

  /// A successful result wrapping [data].
  const factory Result.success(T data) = Success<T>;

  /// A failed result wrapping a named [failure].
  const factory Result.failure(Failure failure) = ResultFailure<T>;

  /// Whether this is a [Success].
  bool get isSuccess => this is Success<T>;

  /// Whether this is a [ResultFailure].
  bool get isFailure => this is ResultFailure<T>;

  /// The data if this is a [Success], else `null`.
  T? get dataOrNull => switch (this) {
        Success<T>(:final data) => data,
        ResultFailure<T>() => null,
      };

  /// The failure if this is a [ResultFailure], else `null`.
  Failure? get failureOrNull => switch (this) {
        Success<T>() => null,
        ResultFailure<T>(:final failure) => failure,
      };

  /// Folds both cases into a single value of type [R].
  R when<R>({
    required R Function(T data) onSuccess,
    required R Function(Failure failure) onFailure,
  }) =>
      switch (this) {
        Success<T>(:final data) => onSuccess(data),
        ResultFailure<T>(:final failure) => onFailure(failure),
      };
}

/// The success variant of [Result].
final class Success<T> extends Result<T> {
  const Success(this.data);

  /// The wrapped success value.
  final T data;
}

/// The failure variant of [Result], carrying a named [Failure].
final class ResultFailure<T> extends Result<T> {
  const ResultFailure(this.failure);

  /// The wrapped named failure.
  final Failure failure;
}
