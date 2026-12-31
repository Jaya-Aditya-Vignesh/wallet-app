import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/delta_event.dart';

/// Appends JSONL delta events to this device's own `changes_<device_id>.jsonl`.
class DeltaLogWriter {
  DeltaLogWriter({required Future<File> Function() fileProvider})
      : _fileProvider = fileProvider;

  factory DeltaLogWriter.forFile(File file) =>
      DeltaLogWriter(fileProvider: () async => file);

  final Future<File> Function() _fileProvider;
  Future<void> _serialQueue = Future.value();

  Future<File> getLogFile() => _fileProvider();

  Future<void> append(DeltaEvent event) => appendAll([event]);

  /// Serializes writes so concurrent mutations never interleave partial JSON lines.
  Future<void> appendAll(List<DeltaEvent> events) {
    if (events.isEmpty) return Future.value();
    final completer = Completer<void>();
    _serialQueue = _serialQueue.then((_) async {
      try {
        final file = await _fileProvider();
        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }
        final buffer = StringBuffer();
        for (final event in events) {
          buffer.writeln(event.toJsonLine());
        }
        final sink = file.openWrite(mode: FileMode.append, encoding: utf8);
        try {
          sink.write(buffer.toString());
          await sink.flush();
        } finally {
          await sink.close();
        }
        completer.complete();
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<List<String>> readLines() async {
    final file = await _fileProvider();
    if (!await file.exists()) return const [];
    final content = await file.readAsString(encoding: utf8);
    if (content.isEmpty) return const [];
    return const LineSplitter()
        .convert(content)
        .where((line) => line.trim().isNotEmpty)
        .toList(growable: false);
  }
}
