## Unreleased

### 3.0.0-dev.1

- Rebuild Oref as a Dart 3.13+ package over alien_signals and listen.
- Expose Signal and Computed as ValueListenable-compatible Readable values.
  Share a single upstream observer while external listeners are registered.
- Support synchronous effects with cleanup, reusable reactive scopes, batching
  and untracked reads.
- Construct typed asynchronous operations directly with `Command(fn)` and
  observe their `running` and `error` state. Report observer failures separately
  so each call keeps its own result or exception.
- Add five Dart examples and share a profile editor across Flutter, Jaspr and
  DartNative, with a separate project for each host.
- Ship the `oref-state-management` agent skill with the package.

This development API replaces the earlier runtime. Oref 2.x integrations,
widget helpers and developer tooling are not included.
