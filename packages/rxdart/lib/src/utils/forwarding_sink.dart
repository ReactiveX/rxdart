import 'dart:async';

import 'package:rxdart/src/utils/error_and_stacktrace.dart';
import 'package:rxdart/src/utils/subscription.dart';

/// A [Sink] that supports event hooks.
///
/// This makes it suitable for certain rx transformers that need to
/// take action after onListen, onPause, onResume or onCancel.
///
/// The [ForwardingSink] has been designed to handle asynchronous events from
/// [Stream]s. See, for example, [Stream.eventTransformed] which uses
/// `EventSink`s to transform events.
abstract class ForwardingSink<T, R> {
  EventSink<R>? _sink;
  late UpstreamSubscription _upstream;

  /// The output sink.
  /// @nonVirtual
  /// @internal
  EventSink<R> get sink =>
      _sink ?? (throw StateError('Must call setSink(sink) before accessing!'));

  /// Access to the source subscription for operators that need to control it.
  UpstreamSubscription get upstream => _upstream;

  /// Connect the operator to the output and to the source subscription.
  /// @nonVirtual
  /// @internal
  void setSink(EventSink<R> sink, UpstreamSubscription upstream) {
    _sink = sink;
    _upstream = upstream;
  }

  /// Handle data event
  void onData(T data);

  /// Handle error event
  void onError(Object error, StackTrace st);

  /// Handle close event
  void onDone();

  /// Fires when a listener subscribes on the underlying [Stream].
  /// Returns a [Future] to delay listening to source [Stream].
  FutureOr<void> onListen();

  /// Notification that the downstream subscription has paused.
  void onPause() {}

  /// Notification that the downstream subscription can receive input again.
  void onResume() {}

  /// Pause the sink's inputs when the forwarding policy propagates pauses.
  void pauseInputs() {}

  /// Resume the sink's inputs when the forwarding policy propagates pauses.
  void resumeInputs() {}

  /// Fires when a subscriber cancels.
  FutureOr<void> onCancel();
}

/// @internal
/// @nodoc
extension EventSinkExtension<T> on EventSink<T> {
  /// @internal
  /// @nodoc
  void addErrorAndStackTrace(ErrorAndStackTrace errorAndSt) =>
      addError(errorAndSt.error, errorAndSt.stackTrace);
}
