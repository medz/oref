import 'package:material_ui/material_ui.dart';
import 'package:oref/flutter.dart';

// Global: one value for the whole program.
final darkMode = Signal(false);

// Shared: one store for the widgets below its provider.
final class TaskStore() extends Store {
  final tasks = ReactiveMap<String, bool>({});
  late final remaining = Computed(
    () => tasks.values.where((done) => !done).length,
  );
}

void main() => runApp(const TasksApp());

class const TasksApp({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => StoreProvider(
    create: (_) => TaskStore(),
    child: Watch(
      (_) => MaterialApp(
        theme: ThemeData(brightness: darkMode.value ? .dark : .light),
        home: const TasksPage(),
      ),
    ),
  );
}

class const TasksPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final store = context.store<TaskStore>();
    return Scaffold(
      appBar: AppBar(
        title: Watch((_) => Text('${store.remaining.value} left')),
        actions: [
          IconButton(
            tooltip: 'Toggle theme',
            onPressed: () => darkMode.value = !darkMode.value,
            icon: const Icon(Icons.contrast),
          ),
        ],
      ),
      body: Column(
        children: [
          const NewTask(),
          Expanded(
            child: Watch(
              (_) => ListView(
                children: [
                  for (final MapEntry(key: name, value: done)
                      in store.tasks.entries)
                    CheckboxListTile(
                      title: Text(name),
                      value: done,
                      onChanged: (_) => store.tasks[name] = !done,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class const NewTask({super.key}) extends StatelessWidget {
  // Local: a draft that nothing else needs.
  @override
  Widget build(BuildContext context) => Local(
    create: () => Field(''),
    builder: (context, draft) {
      final name = draft.value.trim();
      return ListTile(
        title: TextFieldBuilder(
          field: draft,
          builder: (_, controller) => TextField(
            controller: controller,
            decoration: const InputDecoration(hintText: 'New task'),
          ),
        ),
        trailing: FilledButton(
          onPressed: name.isEmpty
              ? null
              : () {
                  context.store<TaskStore>().tasks[name] = false;
                  draft.reset();
                },
          child: const Text('Add'),
        ),
      );
    },
  );
}
