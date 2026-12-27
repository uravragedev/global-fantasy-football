import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'clock_provider.g.dart';

/// The only source of the current time, so that tests can set it.
class Clock {
  const Clock();

  DateTime now() => DateTime.now().toUtc();
}

@Riverpod(keepAlive: true)
Clock clock(Ref ref) => const Clock();
