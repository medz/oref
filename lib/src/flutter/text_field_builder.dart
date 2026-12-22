import 'package:flutter/widgets.dart';

import '../form.dart';
import 'watch.dart';

/// Connects a text [field] to a controller for any text input widget.
///
/// Typing updates the field. A reset or another change to the field updates the
/// input. The builder runs again when a value it reads changes.
class TextFieldBuilder({
  required final Field<String> field,
  required final Widget Function(
    BuildContext context,
    TextEditingController controller,
  )
  builder,
  super.key,
}) extends StatefulWidget {
  @override
  State<TextFieldBuilder> createState() => _TextFieldBuilderState();
}

class _TextFieldBuilderState() extends State<TextFieldBuilder> {
  late final _controller = TextEditingController(text: widget.field.value)
    ..addListener(_edited);

  @override
  void initState() {
    super.initState();
    widget.field.addListener(_changed);
  }

  @override
  void didUpdateWidget(TextFieldBuilder old) {
    super.didUpdateWidget(old);
    if (old.field == widget.field) return;
    old.field.removeListener(_changed);
    widget.field.addListener(_changed);
    _changed();
  }

  // Selection changes also notify, so compare the text in both directions.
  void _edited() {
    if (_controller.text != widget.field.value) {
      widget.field.value = _controller.text;
    }
  }

  void _changed() {
    if (_controller.text != widget.field.value) {
      _controller.text = widget.field.value;
    }
  }

  @override
  void dispose() {
    widget.field.removeListener(_changed);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Watch((context) => widget.builder(context, _controller));
}
