import 'package:listen/listen.dart';

import 'effects.dart';
import 'mutation.dart';
import 'publish.dart';
import 'values.dart';

/// One editable value with its saved copy and validation.
///
/// [validate] returns a message for a problem, or null. It can read other
/// fields and runs again when they change.
final class Field<T>(T initial, {final String? Function(T value)? validate})
    implements Readable<T> {
  final _value = Signal(initial);
  final _saved = Signal(initial);
  final _touched = Signal(false);
  final _rejection = Signal<String?>(null);
  late final _problem = Computed(
    () => validate?.call(_value.value) ?? _rejection.value,
  );

  @override
  T get value => _value.value;

  set value(T next) => batch(() {
    _value.value = next;
    _touched.value = true;
    _rejection.value = null;
  });

  /// Whether the value differs from the last saved one.
  bool get dirty => _value.value != _saved.value;

  bool get valid => _problem.value == null;

  /// The problem to show. Empty until the value changes or its form is
  /// submitted, so a new form does not open full of errors.
  String? get error => _touched.value ? _problem.value : null;

  /// Returns to the last saved value.
  void reset() => batch(() {
    _value.value = _saved.value;
    _touched.value = false;
    _rejection.value = null;
  });

  void _reject(String message) => _rejection.value = message;
  void _accept(Object? sent) => _saved.value = sent as T;

  @override
  void addListener(VoidCallback listener) => _value.addListener(listener);
  @override
  void removeListener(VoidCallback listener) => _value.removeListener(listener);
}

/// Submits a group of fields.
///
/// After a success, each field's saved copy becomes the value that was sent.
/// Edits made during the request stay in place and count as unsaved.
final class FormModel<R>(
  final List<Field<Object?>> fields,
  final Future<MutationResult<R>> Function() _send, {
  // Turns a server error into messages for fields. An empty map means that the
  // error is not about a field, so it becomes [error].
  final Map<Field<Object?>, String> Function(Object error)? _fieldErrors,
}) {
  final _submitting = Signal(false);
  final _error = Signal<Object?>(null);

  bool get dirty => fields.any((field) => field.dirty);
  bool get valid => fields.every((field) => field.valid);
  bool get submitting => _submitting.value;
  bool get canSubmit => valid && !submitting;

  /// The last failure that does not belong to a field.
  Object? get error => _error.value;

  /// Shows every problem and sends the form if there is none.
  Future<MutationResult<R>> submit() async {
    if (submitting) return const Dropped();
    final ready = valid;
    final sent = [for (final field in fields) field.value];
    Future<MutationResult<R>>? request;
    // The request starts before observers run, so they cannot change its input.
    publish(() {
      for (final field in fields) {
        field._touched.value = true;
      }
      if (!ready) return;
      _submitting.value = true;
      _error.value = null;
      request = Future.sync(() => untracked(_send));
    });
    if (!ready) return const Dropped();

    MutationResult<R>? result;
    try {
      return result = await request!;
    } finally {
      publish(() {
        _submitting.value = false;
        if (result case final result?) _settle(result, sent);
      });
    }
  }

  void _settle(MutationResult<R> result, List<Object?> sent) {
    switch (result) {
      case Committed():
        for (final (index, field) in fields.indexed) {
          field._accept(sent[index]);
        }
      case Failed(:final error):
        final messages = _fieldErrors?.call(error) ?? const {};
        for (final (index, field) in fields.indexed) {
          // The server judged the value it was sent, not a newer one.
          if (messages[field] case final message?
              when field.value == sent[index]) {
            field._reject(message);
          }
        }
        if (messages.isEmpty) _error.value = error;
      case Superseded() || Dropped():
    }
  }

  void reset() => batch(() {
    _error.value = null;
    for (final field in fields) {
      field.reset();
    }
  });
}
