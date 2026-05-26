import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/assistant_context.dart';

/// Tracks current screen and user context for the assistant.
final assistantContextProvider = StateProvider<AssistantContext>(
  (ref) => const AssistantContext(),
);
