import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/business_model.dart';
import '../repositories/search_repository.dart';
import '../../settings/providers/profile_provider.dart';

// State class for Search
class SearchState {
  static const _unset = Object();

  final bool isLoading;
  final List<Business> results;
  final String? error;
  final String query;
  final String? category;
  final double? minRating;

  SearchState({
    this.isLoading = false,
    this.results = const [],
    this.error,
    this.query = '',
    this.category,
    this.minRating,
  });

  SearchState copyWith({
    bool? isLoading,
    List<Business>? results,
    String? error,
    String? query,
    Object? category = _unset,
    Object? minRating = _unset,
  }) {
    return SearchState(
      isLoading: isLoading ?? this.isLoading,
      results: results ?? this.results,
      error: error ?? this.error,
      query: query ?? this.query,
      category: category == _unset ? this.category : category as String?,
      minRating: minRating == _unset ? this.minRating : minRating as double?,
    );
  }
}

// Notifier class using Riverpod 2.0 Notifier
class SearchNotifier extends Notifier<SearchState> {
  Timer? _debounceTimer;

  @override
  SearchState build() {
    // Clean up timer when provider is destroyed
    ref.onDispose(() {
      _debounceTimer?.cancel();
    });
    return SearchState();
  }

  void onQueryChanged(String query) {
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();

    state = state.copyWith(query: query);

    // Check for minimum length (e.g. 3 characters) to avoid "Prompt too short" error
    if (query.trim().length < 3) {
      state = state.copyWith(results: [], isLoading: false, error: null);
      return;
    }

    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      _performSearch(query);
    });
  }

  void submitQuery(String query) {
    _debounceTimer?.cancel();
    state = state.copyWith(query: query);
    if (query.trim().length < 3) {
      state = state.copyWith(results: [], isLoading: false, error: null);
      return;
    }
    _performSearch(query);
  }

  void setCategory(String? category) {
    state = state.copyWith(category: category);
    final q = state.query.trim();
    if (q.length < 3) return;
    _debounceTimer?.cancel();
    _performSearch(q);
  }

  void setMinRating(double? minRating) {
    state = state.copyWith(minRating: minRating);
    final q = state.query.trim();
    if (q.length < 3) return;
    _debounceTimer?.cancel();
    _performSearch(q);
  }

  Future<void> _performSearch(String query) async {
    state = state.copyWith(isLoading: true, error: null);

    // In Notifier, we can read other providers using ref.read
    final repository = ref.read(searchRepositoryProvider);
    final profileState = ref.read(profileProvider);
    final clientId = profileState.value?.id;

    try {
      final response = await repository.search(
        query,
        clientId: clientId,
        category: state.category,
        minRating: state.minRating,
      );

      // Empty results are valid — show them as-is, not as an error
      state = state.copyWith(
        isLoading: false,
        results: response.results,
        error: null,
      );
    } catch (e) {
      final errorMessage = e.toString().replaceAll('Exception: ', '');
      state = state.copyWith(isLoading: false, error: errorMessage);
    }
  }
}

// Global Provider
final searchProvider = NotifierProvider<SearchNotifier, SearchState>(
  SearchNotifier.new,
);
