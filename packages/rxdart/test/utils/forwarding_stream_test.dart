import 'dart:async';

import 'package:rxdart/src/utils/forwarding_sink.dart';
import 'package:rxdart/src/utils/forwarding_stream.dart';
import 'package:test/test.dart';

void main() {
  test('forwardStream notifies each broadcast listener without pausing inputs',
      () async {
    final source = StreamController<int>.broadcast(sync: true);
    final sinks = <_RecordingSink>[];
    final output = forwardStream(source.stream, () {
      final sink = _RecordingSink();
      sinks.add(sink);
      return sink;
    });
    final receivedA = <int>[], receivedB = <int>[];
    final a = output.listen(receivedA.add);
    final b = output.listen(receivedB.add);
    addTearDown(a.cancel);
    addTearDown(b.cancel);

    a.pause();
    source.add(1);
    expect(sinks.first.callbacks, ['pause']);
    expect(sinks.first.inputs, [1]);
    expect(receivedA, isEmpty);
    expect(receivedB, [1]);

    a.resume();
    await pumpEventQueue();
    expect(sinks.first.callbacks, ['pause', 'resume']);
    expect(sinks.last.callbacks, isEmpty);
    expect(receivedA, [1]);

    await source.close();
  });
}

class _RecordingSink extends ForwardingSink<int, int> {
  final callbacks = <String>[];
  final inputs = <int>[];

  @override
  void onData(int data) {
    inputs.add(data);
    sink.add(data);
  }

  @override
  void onError(Object error, StackTrace stackTrace) =>
      sink.addError(error, stackTrace);

  @override
  void onDone() => sink.close();

  @override
  void onListen() {}

  @override
  void onPause() => callbacks.add('pause');

  @override
  void onResume() => callbacks.add('resume');

  @override
  void pauseInputs() => callbacks.add('pause inputs');

  @override
  void resumeInputs() => callbacks.add('resume inputs');

  @override
  void onCancel() {}
}
