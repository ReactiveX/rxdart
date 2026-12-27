import 'dart:async';

import 'package:rxdart/src/utils/forwarding_sink.dart';
import 'package:rxdart/src/utils/forwarding_stream.dart';
import 'package:rxdart/src/utils/future.dart';

class _TakeUntilStreamSink<S, T> extends ForwardingSink<S, S> {
  final Stream<T> _otherStream;
  StreamSubscription<T>? _otherSubscription;
  Future<void>? _cleanup;
  bool _stopped = false;

  _TakeUntilStreamSink(this._otherStream);

  @override
  void onData(S data) {
    if (!_stopped) sink.add(data);
  }

  @override
  void onError(Object e, StackTrace st) {
    if (!_stopped) sink.addError(e, st);
  }

  @override
  void onDone() => _stop();

  void _stop() {
    if (_stopped) return;
    _stopped = true;

    // Apply the cutoff now. A notifier can fire while stream.listen is still
    // returning, so start cleanup once both subscriptions can be accessed.
    final cleanup = _cleanup = Future<void>.microtask(
      () => waitTwoFutures(upstream.cancel(), _cancelOther()),
    );
    // Observe cleanup errors here even when downstream has buffered done.
    // onCancel still returns the original future to the downstream listener.
    cleanup.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    sink.close();
  }

  Future<void>? _cancelOther() {
    final subscription = _otherSubscription;
    _otherSubscription = null;
    return subscription?.cancel();
  }

  @override
  Future<void>? onCancel() {
    _stopped = true;
    return _cleanup ?? _cancelOther();
  }

  @override
  void onListen() => _otherSubscription = _otherStream.listen(
        (_) => _stop(),
        onError: onError,
        onDone: _stop,
      );

  @override
  void pauseInputs() => _otherSubscription?.pause();

  @override
  void resumeInputs() => _otherSubscription?.resume();
}

/// Returns the values from the source stream sequence until the other
/// stream sequence produces a value.
///
/// ### Example
///
///     MergeStream([
///         Stream.fromIterable([1]),
///         TimerStream(2, Duration(minutes: 1))
///       ])
///       .transform(TakeUntilStreamTransformer(
///         TimerStream(3, Duration(seconds: 10))))
///       .listen(print); // prints 1
class TakeUntilStreamTransformer<S, T> extends StreamTransformerBase<S, S> {
  /// The [Stream] which closes this [Stream] as soon as it emits an event.
  final Stream<T> otherStream;

  /// Constructs a [StreamTransformer] which emits events from the source [Stream],
  /// until [otherStream] fires.
  TakeUntilStreamTransformer(this.otherStream);

  @override
  Stream<S> bind(Stream<S> stream) =>
      forwardStream(stream, () => _TakeUntilStreamSink(otherStream));
}

/// Extends the Stream class with the ability receive events from the source
/// Stream until another Stream produces a value.
extension TakeUntilExtension<T> on Stream<T> {
  /// Returns the values from the source Stream sequence until the other Stream
  /// sequence produces a value.
  ///
  /// ### Example
  ///
  ///     MergeStream([
  ///         Stream.fromIterable([1]),
  ///         TimerStream(2, Duration(minutes: 1))
  ///       ])
  ///       .takeUntil(TimerStream(3, Duration(seconds: 10)))
  ///       .listen(print); // prints 1
  Stream<T> takeUntil<S>(Stream<S> otherStream) =>
      TakeUntilStreamTransformer<T, S>(otherStream).bind(this);
}
