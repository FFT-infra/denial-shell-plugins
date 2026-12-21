/// Riverpod provider exposing live native audio output level, mute state, and
/// volume step events from `denial_flutter_sdk`.
library;

import 'package:denial_flutter_sdk/system_services.dart'
    show AudioLevelState, audioServiceProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Live stream of native audio level, hardware mute, and key-limit events.
final audioLevelStateProvider = StreamProvider<AudioLevelState>(
  (ref) => ref.watch(audioServiceProvider).states,
);
