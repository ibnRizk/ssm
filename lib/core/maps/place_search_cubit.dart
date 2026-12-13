import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../error/failures.dart';
import '../location/geo_point.dart';
import 'map_place.dart';
import 'maps_repository.dart';
import 'place_search_state.dart';

/// Screen-scoped, beside a pin-on-map picker: searches places as the
/// customer types, flies the map to a picked result, and names the address
/// under the pin.
///
/// Every lookup fails silently — until the server's Google key is set they
/// all do — leaving the pin and GPS to work exactly as without search: no
/// suggestions, no address line, never an error.
class PlaceSearchCubit extends Cubit<PlaceSearchState> {
  final MapsRepository repository;

  /// How long typing must pause before a search is sent.
  final Duration debounce;

  /// Shorter text isn't searched: one letter matches half the country.
  final int minQueryLength;

  PlaceSearchCubit({
    required this.repository,
    this.debounce = const Duration(milliseconds: 400),
    this.minQueryLength = 2,
  }) : super(const PlaceSearchState());

  Timer? _debounceTimer;

  /// Bumped by each keystroke; a search answering an older one is dropped.
  int _searchGeneration = 0;

  /// Bumped by each pin move or pick; a lookup answering an older pin is
  /// dropped — the customer may drag on while one is in flight.
  int _pinGeneration = 0;
  int _selections = 0;

  void queryChanged(String text) {
    _debounceTimer?.cancel();
    final int generation = ++_searchGeneration;
    final String query = text.trim();
    if (query.length < minQueryLength) {
      emit(
        state.copyWith(
          suggestions: const <PlaceSuggestion>[],
          searching: false,
        ),
      );
      return;
    }
    emit(state.copyWith(searching: true));
    _debounceTimer = Timer(debounce, () => _search(query, generation));
  }

  Future<void> _search(String query, int generation) async {
    final Either<Failure, List<PlaceSuggestion>> result = await repository
        .searchPlaces(query);
    if (isClosed || generation != _searchGeneration) return;
    emit(
      state.copyWith(
        searching: false,
        suggestions: result.getOrElse(() => const <PlaceSuggestion>[]),
      ),
    );
  }

  /// Hides the suggestions, e.g. when the search field is cleared.
  void clearSuggestions() {
    _debounceTimer?.cancel();
    _searchGeneration++;
    emit(
      state.copyWith(suggestions: const <PlaceSuggestion>[], searching: false),
    );
  }

  /// Looks the result up and announces it in [PlaceSearchState.selection].
  /// The search result's own text stands in for an address the details
  /// don't carry. If the lookup fails, nothing moves.
  Future<void> select(PlaceSuggestion suggestion) async {
    clearSuggestions();
    final int generation = ++_pinGeneration;
    // Already located by the search: no lookup to wait for.
    if (suggestion.point case final GeoPoint point) {
      final ResolvedPlace place = ResolvedPlace(
        point: point,
        address: suggestion.description,
      );
      emit(
        state.copyWith(
          address: () => place.address,
          selection: PlaceSelection(place, ++_selections),
        ),
      );
      return;
    }
    final Either<Failure, ResolvedPlace> result = await repository.placeDetails(
      suggestion.placeId,
    );
    if (isClosed || generation != _pinGeneration) return;
    result.fold((_) {}, (ResolvedPlace place) {
      final ResolvedPlace named = ResolvedPlace(
        point: place.point,
        address: place.address ?? suggestion.description,
      );
      emit(
        state.copyWith(
          address: () => named.address,
          selection: PlaceSelection(named, ++_selections),
        ),
      );
    });
  }

  /// The customer settled the pin at [point] (dragged the map, or the GPS
  /// put it there): the address of the old spot no longer applies, and
  /// the new one is looked up.
  Future<void> pinMoved(GeoPoint point) async {
    final int generation = ++_pinGeneration;
    if (state.address != null) emit(state.copyWith(address: () => null));
    final Either<Failure, String> result = await repository.addressAt(point);
    if (isClosed || generation != _pinGeneration) return;
    result.fold((_) {}, (String address) {
      emit(state.copyWith(address: () => address));
    });
  }

  @override
  Future<void> close() {
    _debounceTimer?.cancel();
    return super.close();
  }
}
