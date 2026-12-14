import 'dart:convert';
import 'dart:isolate';

// Top-level helpers on purpose: a closure created inside an instance method
// captures `this`, and objects holding Futures, Timers or HTTP clients cannot
// be sent to another isolate (Isolate.run then throws). These closures only
// capture their argument.

/// JSON-decodes [text] on a background isolate.
Future<Object?> jsonDecodeOffThread(String text) =>
    Isolate.run(() => jsonDecode(text));

/// JSON-encodes [value] (plain maps/lists/primitives) on a background isolate.
Future<String> jsonEncodeOffThread(Object? value) =>
    Isolate.run(() => jsonEncode(value));

/// Runs [compute] with [input] on a background isolate. [compute] must be a
/// top-level or static function.
Future<R> runOffThread<T, R>(R Function(T) compute, T input) =>
    Isolate.run(() => compute(input));
