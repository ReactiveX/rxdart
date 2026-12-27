import 'dart:async';

import 'package:rxdart/src/utils/future.dart';

/// @internal
/// Manages the source subscription of a forwarding connection.
class UpstreamSubscription {
  StreamSubscription<void>? _subscription;
  Future<void>? _cancellation;

  /// Store the subscription once the source's listen call returns.
  void attach(StreamSubscription<void> subscription) =>
      _subscription = subscription;

  /// Pause delivery from the source.
  void pause() => _subscription?.pause();

  /// Resume delivery from the source.
  void resume() => _subscription?.resume();

  /// Cancel the source and retain its cleanup future for subsequent calls.
  Future<void>? cancel() {
    final subscription = _subscription;
    if (subscription == null) return _cancellation;

    _subscription = null;
    return _cancellation = subscription.cancel();
  }
}

/// @internal
/// Extensions for [Iterable] of [StreamSubscription]s.
extension StreamSubscriptionsIterableExtensions
    on Iterable<StreamSubscription<void>> {
  /// @internal
  /// Pause all subscriptions.
  void pauseAll([Future<void>? resumeSignal]) {
    for (final s in this) {
      s.pause(resumeSignal);
    }
  }

  /// @internal
  /// Resume all subscriptions.
  void resumeAll() {
    for (final s in this) {
      s.resume();
    }
  }
}

/// @internal
/// Extensions for [Iterable] of [StreamSubscription]s.
extension StreamSubscriptionsIterableExtension
    on Iterable<StreamSubscription<void>> {
  /// @internal
  /// Cancel all subscriptions.
  Future<void>? cancelAll() =>
      waitFuturesList([for (final s in this) s.cancel()]);
}
