import 'package:equatable/equatable.dart';

import 'map_place.dart';

class PlaceSearchState extends Equatable {
  /// What matches the typed text; empty while it's too short, nothing
  /// matches, or the search is unavailable.
  final List<PlaceSuggestion> suggestions;

  /// A search for the typed text is on its way.
  final bool searching;

  /// The address at the pin, in words; null until it's looked up, while
  /// the pin moves, and whenever it can't be.
  final String? address;

  /// The search result the customer picked — the map flies there. A new
  /// [PlaceSelection] each pick, so picking the same place twice still
  /// moves the map.
  final PlaceSelection? selection;

  const PlaceSearchState({
    this.suggestions = const <PlaceSuggestion>[],
    this.searching = false,
    this.address,
    this.selection,
  });

  PlaceSearchState copyWith({
    List<PlaceSuggestion>? suggestions,
    bool? searching,
    String? Function()? address,
    PlaceSelection? selection,
  }) => PlaceSearchState(
    suggestions: suggestions ?? this.suggestions,
    searching: searching ?? this.searching,
    address: address == null ? this.address : address(),
    selection: selection ?? this.selection,
  );

  @override
  List<Object?> get props => [suggestions, searching, address, selection];
}

class PlaceSelection extends Equatable {
  final ResolvedPlace place;

  /// Tells one pick from the next.
  final int sequence;

  const PlaceSelection(this.place, this.sequence);

  @override
  List<Object?> get props => [place, sequence];
}
