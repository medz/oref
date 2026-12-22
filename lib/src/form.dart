import 'package:listen/listen.dart';

import 'effects.dart';
import 'mutation.dart';
import 'publish.dart';
import 'values.dart';

/// Something a [FormModel] can submit: a [Field] or a [FieldList].
sealed class FormPart() {
  Iterable<Field<Object?>> get _fields;

  /// Whether anything differs from the last saved copy.
  bool get dirty;
  bool get valid;

  /// Returns to the last saved copy.
  void reset();

  void _touch();

  /// Remembers what is sent now. Call the result once it is saved.
  void Function() _capture();
}

/// One editable value with its saved copy and validation.
///
/// [validate] returns a message for a problem, or null. It can read other
/// fields and runs again when they change.
///
/// `check` asks a server about a changed value that passed [validate], once
/// changes pause for `checkDelay`. Its message shows in [error] as an early hint.
/// It never affects [valid] or holds up a submit, so the server must still
/// decide when it receives the form.
final class Field<T>(
  T initial, {
  final String? Function(T value)? validate,
  final Future<String?> Function(T value)? _check,
  final Duration _checkDelay = const .new(milliseconds: 300),
}) implements Readable<T>, FormPart {
  final _value = Signal(initial);
  final _saved = Signal(initial);
  final _touched = Signal(false);
  final _rejection = Signal<String?>(null);
  final _hint = Signal<String?>(null);
  late final _problem = Computed(
    () => validate?.call(_value.value) ?? _rejection.value,
  );
  late final _checks = switch (_check) {
    null => null,
    final check => Mutation<T, String?>.autosave(
      check,
      delay: _checkDelay,
      commit: (checked, message) {
        if (checked == _value.value) _hint.value = message;
      },
    ),
  };

  @override
  T get value => _value.value;

  set value(T next) {
    batch(() {
      _value.value = next;
      _touched.value = true;
      _rejection.value = null;
      _dropHint();
    });
    untracked(() {
      // An observer may have replaced the value that was just set.
      if (dirty && valid) _checks?.run(value);
    });
  }

  @override
  bool get dirty => _value.value != _saved.value;

  @override
  bool get valid => _problem.value == null;

  /// Whether a `check` is waiting or running.
  bool get checking => _checks?.running.value ?? false;

  /// The problem to show. Empty until the value changes or its form is
  /// submitted, so a new form does not open full of errors.
  String? get error => _touched.value ? _problem.value ?? _hint.value : null;

  void _dropHint() {
    _checks?.cancel();
    _hint.value = null;
  }

  @override
  void reset() => batch(() {
    _value.value = _saved.value;
    _touched.value = false;
    _rejection.value = null;
    _dropHint();
  });

  @override
  Iterable<Field<Object?>> get _fields => [this];

  @override
  void _touch() => _touched.value = true;

  @override
  void Function() _capture() {
    // After a save the server would report the user's own value as taken.
    _checks?.cancel();
    final sent = _value.value;
    return () {
      _saved.value = sent;
      // The same applies to a check that ran before or during the request.
      if (_value.value == sent) _dropHint();
    };
  }

  @override
  void addListener(VoidCallback listener) => _value.addListener(listener);
  @override
  void removeListener(VoidCallback listener) => _value.removeListener(listener);
}

/// Rows that the user can add, remove and reorder. Each row holds fields.
///
/// `fieldsOf` returns the fields of a row. Use a record or a class for a row
/// with several of them.
final class FieldList<R>(
  List<R> initial,
  final Iterable<Field<Object?>> Function(R row) _fieldsOf, {
  final String? Function(List<R> rows)? validate,
}) implements FormPart {
  final _rows = Signal<List<R>>(.unmodifiable(initial));
  final _saved = Signal<List<R>>(.unmodifiable(initial));
  final _touched = Signal(false);

  List<R> get rows => _rows.value;

  void add(R row) => _edit((rows) => rows.add(row));
  void insert(int index, R row) => _edit((rows) => rows.insert(index, row));
  void remove(R row) => _edit((rows) => rows.remove(row));

  /// Moves a row so that it ends up at index [to].
  void move(int from, int to) =>
      _edit((rows) => rows.insert(to, rows.removeAt(from)));

  void _edit(void Function(List<R> rows) change) => batch(() {
    final next = [...untracked(() => rows)];
    change(next);
    _rows.value = .unmodifiable(next);
    _touched.value = true;
  });

  @override
  bool get dirty {
    final saved = _saved.value;
    return rows.length != saved.length ||
        rows.indexed.any((row) => row.$2 != saved[row.$1]) ||
        _fields.any((field) => field.dirty);
  }

  String? get _problem => validate?.call(rows);

  @override
  bool get valid => _problem == null && _fields.every((field) => field.valid);

  /// The problem with the list itself. Its rows report their own.
  String? get error => _touched.value ? _problem : null;

  @override
  void reset() => batch(() {
    _rows.value = _saved.value;
    _touched.value = false;
    for (final field in _fields) {
      field.reset();
    }
  });

  @override
  Iterable<Field<Object?>> get _fields => rows.expand(_fieldsOf);

  @override
  void _touch() {
    _touched.value = true;
    for (final field in _fields) {
      field._touch();
    }
  }

  @override
  void Function() _capture() {
    final sent = rows;
    final saves = [for (final field in _fields) field._capture()];
    return () {
      _saved.value = sent;
      for (final save in saves) {
        save();
      }
    };
  }
}

/// Submits a group of fields.
///
/// After a success, each field's saved copy becomes the value that was sent.
/// Edits made during the request stay in place and count as unsaved.
final class FormModel<R>(
  final List<FormPart> fields,
  final Future<MutationResult<R>> Function() _send, {
  // Turns a server error into messages for fields. An empty map means that the
  // error is not about a field, so it becomes [error].
  final Map<Field<Object?>, String> Function(Object error)? _fieldErrors,
}) {
  final _submitting = Signal(false);
  final _error = Signal<Object?>(null);

  bool get dirty => fields.any((part) => part.dirty);
  bool get valid => fields.every((part) => part.valid);
  bool get submitting => _submitting.value;
  bool get canSubmit => valid && !submitting;

  /// The last failure that does not belong to a field.
  Object? get error => _error.value;

  /// Shows every problem and sends the form if there is none.
  Future<MutationResult<R>> submit() async {
    if (submitting) return const Dropped();
    final ready = valid;
    final sent = {
      for (final part in fields)
        for (final field in part._fields) field: field.value,
    };
    late final List<void Function()> saves;
    late final Future<MutationResult<R>> request;
    // The request starts before observers run, so they cannot change its input.
    publish(() {
      for (final part in fields) {
        part._touch();
      }
      if (!ready) return;
      _submitting.value = true;
      _error.value = null;
      saves = [for (final part in fields) part._capture()];
      request = Future.sync(() => untracked(_send));
    });
    if (!ready) return const Dropped();

    MutationResult<R>? result;
    try {
      return result = await request;
    } finally {
      publish(() {
        _submitting.value = false;
        switch (result) {
          case Committed():
            for (final save in saves) {
              save();
            }
          case Failed(:final error):
            _reject(error, sent);
          case Superseded() || Dropped() || null:
        }
      });
    }
  }

  void _reject(Object error, Map<Field<Object?>, Object?> sent) {
    final messages = _fieldErrors?.call(error) ?? const {};
    if (messages.isEmpty) _error.value = error;
    for (final MapEntry(key: field, value: message) in messages.entries) {
      // The server judged the value it was sent, not a newer one.
      if (sent.containsKey(field) && field.value == sent[field]) {
        field._rejection.value = message;
      }
    }
  }

  void reset() => batch(() {
    _error.value = null;
    for (final part in fields) {
      part.reset();
    }
  });
}
