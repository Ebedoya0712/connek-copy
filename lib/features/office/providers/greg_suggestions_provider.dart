import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/proactive_suggestion_model.dart';

import 'greg_provider.dart';

class GregSuggestionsNotifier
    extends FamilyAsyncNotifier<List<ProactiveSuggestion>, int> {
  @override
  FutureOr<List<ProactiveSuggestion>> build(int arg) {
    return ref.read(gregServiceProvider).getSuggestions(arg);
  }

  Future<bool> applySuggestion(String suggestionId) async {
    final success = await ref
        .read(gregServiceProvider)
        .applySuggestion(arg, suggestionId);
    if (success) {
      // Optimistically remove or refresh
      ref.invalidateSelf();
      return true;
    }
    return false;
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
  }
}

final gregSuggestionsProvider =
    AsyncNotifierProviderFamily<
      GregSuggestionsNotifier,
      List<ProactiveSuggestion>,
      int
    >(GregSuggestionsNotifier.new);
