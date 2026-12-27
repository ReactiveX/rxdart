import 'dart:async';

import 'package:rxdart/rxdart.dart';
import 'package:test/test.dart';

import '../utils.dart';

Stream<int> _getStream() {
  final controller = StreamController<int>();

  Timer(const Duration(milliseconds: 100), () => controller.add(1));
  Timer(const Duration(milliseconds: 200), () => controller.add(2));
  Timer(const Duration(milliseconds: 300), () => controller.add(3));
  Timer(const Duration(milliseconds: 400), () {
    controller.add(4);
    controller.close();
  });

  return controller.stream;
}

Stream<int> _getOtherStream() {
  final controller = StreamController<int>();

  Timer(const Duration(milliseconds: 250), () {
    controller.add(1);
    controller.close();
  });

  return controller.stream;
}

void main() {
  test('Rx.takeUntil', () async {
    const expectedOutput = [1, 2];
    var count = 0;

    _getStream().takeUntil(_getOtherStream()).listen(expectAsync1((result) {
          expect(expectedOutput[count++], result);
        }, count: expectedOutput.length));
  });

  test('Rx.takeUntil.shouldClose', () async {
    _getStream()
        .takeUntil(Stream<void>.empty())
        .listen(null, onDone: expectAsync0(() => expect(true, isTrue)));
  });

  test('Rx.takeUntil.reusable', () async {
    final transformer = TakeUntilStreamTransformer<int, int>(
        _getOtherStream().asBroadcastStream());
    const expectedOutput = [1, 2];
    var countA = 0, countB = 0;

    _getStream().transform(transformer).listen(expectAsync1((result) {
          expect(expectedOutput[countA++], result);
        }, count: expectedOutput.length));

    _getStream().transform(transformer).listen(expectAsync1((result) {
          expect(expectedOutput[countB++], result);
        }, count: expectedOutput.length));
  });

  test('Rx.takeUntil.asBroadcastStream', () async {
    final stream = _getStream()
        .asBroadcastStream()
        .takeUntil(_getOtherStream().asBroadcastStream());

    // listen twice on same stream
    stream.listen(null);
    stream.listen(null);
    // code should reach here
    await expectLater(true, true);
  });

  test('Rx.takeUntil.error.shouldThrowA', () async {
    final streamWithError =
        Stream<void>.error(Exception()).takeUntil(_getOtherStream());

    streamWithError.listen(null,
        onError: expectAsync2((Exception e, StackTrace s) {
      expect(e, isException);
    }));
  });

  test('Rx.takeUntil.pause.resume', () async {
    late StreamSubscription<int> subscription;
    const expectedOutput = [1, 2];
    var count = 0;

    subscription =
        _getStream().takeUntil(_getOtherStream()).listen(expectAsync1((result) {
              expect(result, expectedOutput[count++]);

              if (count == expectedOutput.length) {
                subscription.cancel();
              }
            }, count: expectedOutput.length));

    subscription.pause();
    subscription.resume();
  });

  group('Rx.takeUntil with a paused broadcast listener', () {
    for (final notifierFirst in [true, false]) {
      test(
        notifierFirst
            ? 'suppresses a source event after the notifier fires'
            : 'delivers a source event that precedes the notifier',
        () async {
          final source = StreamController<int>.broadcast(sync: true);
          final notifier = StreamController<void>.broadcast(sync: true);
          final output = source.stream.takeUntil(notifier.stream);
          final receivedA = <int>[], receivedB = <int>[];
          var doneA = false, doneB = false;
          final a = output.listen(receivedA.add, onDone: () => doneA = true);
          final b = output.listen(receivedB.add, onDone: () => doneB = true);
          addTearDown(a.cancel);
          addTearDown(b.cancel);

          source.add(1);
          a.pause();
          if (notifierFirst) notifier.add(null);
          source.add(2);
          if (!notifierFirst) notifier.add(null);
          source.add(3);
          source.addError(StateError('After the cutoff'));
          await pumpEventQueue();

          final expected = notifierFirst ? [1] : [1, 2];
          expect(receivedB, expected);
          expect(doneB, isTrue);
          expect(receivedA, [1]);
          expect(doneA, isFalse);
          expect(source.hasListener, isFalse);
          expect(notifier.hasListener, isFalse);

          a.resume();
          await pumpEventQueue();
          expect(receivedA, expected);
          expect(doneA, isTrue);

          await source.close();
          await notifier.close();
        },
      );
    }

    for (final cancelWhilePaused in [false, true]) {
      test(
        cancelWhilePaused
            ? 'awaits notifier cleanup when cancelled while paused'
            : 'stops at the notifier event before asynchronous cleanup finishes',
        () async {
          final source = StreamController<int>.broadcast(sync: true);
          final notifiers = <MultiStreamController<void>>[];
          final notifier = Stream<void>.multi(notifiers.add, isBroadcast: true);
          final output = source.stream.takeUntil(notifier);
          final receivedA = <int>[], receivedB = <int>[];
          var doneA = false, doneB = false;
          final a = output.listen(receivedA.add, onDone: () => doneA = true);
          final b = output.listen(receivedB.add, onDone: () => doneB = true);
          final cleanup = Completer<void>();
          notifiers.first.onCancel = () => cleanup.future;
          addTearDown(a.cancel);
          addTearDown(b.cancel);
          addTearDown(() {
            if (!cleanup.isCompleted) cleanup.complete();
          });

          source.add(1);
          a.pause();
          notifiers.first.addSync(null);
          source.add(2);
          Future<void>? cancellation;
          var cancelledA = false;
          if (cancelWhilePaused) {
            cancellation = a.cancel().then((_) {
              cancelledA = true;
            });
          } else {
            a.resume();
          }
          await pumpEventQueue();

          expect(receivedA, [1]);
          expect(doneA, isFalse);
          expect(cancelledA, isFalse);
          expect(receivedB, [1, 2]);
          expect(doneB, isFalse);

          cleanup.complete();
          await cancellation;
          await pumpEventQueue();
          expect(cancelledA, cancelWhilePaused);
          expect(doneA, !cancelWhilePaused);

          source.add(3);
          await source.close();
          await pumpEventQueue();
          expect(receivedB, [1, 2, 3]);
          expect(doneB, isTrue);
        },
      );
    }

    test('returns a notifier cleanup error when cancelling paused output',
        () async {
      final source = StreamController<int>.broadcast(sync: true);
      final notifiers = <MultiStreamController<void>>[];
      final notifier = Stream<void>.multi(notifiers.add, isBroadcast: true);
      final output = source.stream.takeUntil(notifier);
      final receivedB = <int>[];
      final a = output.listen(null);
      final b = output.listen(receivedB.add);
      final cleanup = Completer<void>();
      final error = StateError('Notifier cleanup failed');
      notifiers.first.onCancel = () => cleanup.future;
      addTearDown(b.cancel);

      a.pause();
      notifiers.first.addSync(null);
      await pumpEventQueue();
      cleanup.completeError(error);
      await pumpEventQueue();
      await expectLater(a.cancel(), throwsA(same(error)));

      source.add(1);
      expect(receivedB, [1]);
      await source.close();
    });

    test('detaches a source that starts after the notifier fires during listen',
        () async {
      final notifiers = <MultiStreamController<void>>[];
      final notifier = Stream<void>.multi(notifiers.add, isBroadcast: true);
      final sources = <MultiStreamController<int>>[];
      var cancelledA = false;
      final source = Stream<int>.multi((controller) {
        sources.add(controller);
        if (sources.length == 1) {
          controller.onCancel = () => cancelledA = true;
          notifiers.first.addSync(null);
        }
      }, isBroadcast: true);
      final output = source.takeUntil(notifier);
      final receivedA = <int>[], receivedB = <int>[];
      var doneA = false;
      final a = output.listen(receivedA.add, onDone: () => doneA = true);
      final b = output.listen(receivedB.add);
      addTearDown(a.cancel);
      addTearDown(b.cancel);

      a.pause();
      sources.first.addSync(1);
      sources.last.addSync(2);
      await pumpEventQueue();
      expect(cancelledA, isTrue);
      expect(receivedB, [2]);
      expect(receivedA, isEmpty);
      expect(doneA, isFalse);

      a.resume();
      await pumpEventQueue();
      expect(receivedA, isEmpty);
      expect(doneA, isTrue);
    });
  });

  test('Rx.takeUntil accidental broadcast', () async {
    final controller = StreamController<int>();

    final stream = controller.stream.takeUntil(Stream<int>.empty());

    stream.listen(null);
    expect(() => stream.listen(null), throwsStateError);

    controller.add(1);
  });

  test('Rx.takeUntil.nullable', () {
    nullableTest<String?>(
      (s) => s.takeUntil(Stream<void>.empty()),
    );
  });
}
