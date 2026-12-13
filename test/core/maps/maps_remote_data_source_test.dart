import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/api/api_endpoints.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/maps/map_place.dart';
import 'package:ssm/core/maps/maps_remote_data_source.dart';

import '../../helpers/fake_dio_consumer.dart';

const GeoPoint _turbah = GeoPoint(latitude: 21.2146, longitude: 41.633);
const GeoPoint _mall = GeoPoint(latitude: 21.22, longitude: 41.64);

/// What the live server answered while `map_api_key_server` was empty —
/// with HTTP 200.
const Map<String, dynamic> _placesPermissionDenied = <String, dynamic>{
  'error': <String, dynamic>{
    'code': 403,
    'message': 'Permission denied on the service.',
    'status': 'PERMISSION_DENIED',
  },
};
const Map<String, dynamic> _geocodeRequestDenied = <String, dynamic>{
  'error_message': 'You must use an API key to authenticate each request.',
  'results': <dynamic>[],
  'status': 'REQUEST_DENIED',
};
const Map<String, dynamic> _directionsCurlError = <String, dynamic>{
  'error': 'The requested URL returned error: 403',
};

void main() {
  late FakeDioConsumer consumer;
  late MapsRemoteDataSourceImpl source;

  setUp(() {
    consumer = FakeDioConsumer();
    source = MapsRemoteDataSourceImpl(consumer: consumer);
  });

  group('autocomplete', () {
    test('sends the text as search_text', () async {
      consumer.response = <String, dynamic>{};
      await source.autocomplete('turbah mall');

      expect(consumer.lastPath, ApiEndpoints.placeAutocomplete);
      expect(consumer.lastQuery, <String, dynamic>{
        'search_text': 'turbah mall',
      });
    });

    test('reads Places (New) suggestions, both lines', () async {
      consumer.response = <String, dynamic>{
        'suggestions': <dynamic>[
          <String, dynamic>{
            'placePrediction': <String, dynamic>{
              'placeId': 'p1',
              'text': <String, dynamic>{'text': 'Turbah Mall, Turbah'},
              'structuredFormat': <String, dynamic>{
                'mainText': <String, dynamic>{'text': 'Turbah Mall'},
                'secondaryText': <String, dynamic>{'text': 'Turbah'},
              },
            },
          },
          // A query prediction (no place) is skipped.
          <String, dynamic>{
            'queryPrediction': <String, dynamic>{
              'text': <String, dynamic>{'text': 'turbah'},
            },
          },
        ],
      };

      expect(await source.autocomplete('tur'), const <PlaceSuggestion>[
        PlaceSuggestion(
          placeId: 'p1',
          title: 'Turbah Mall',
          subtitle: 'Turbah',
        ),
      ]);
    });

    test('falls back to the full text without a structured format', () async {
      consumer.response = <String, dynamic>{
        'suggestions': <dynamic>[
          <String, dynamic>{
            'placePrediction': <String, dynamic>{
              'placeId': 'p1',
              'text': <String, dynamic>{'text': 'Turbah Mall, Turbah'},
            },
          },
        ],
      };

      expect(await source.autocomplete('tur'), const <PlaceSuggestion>[
        PlaceSuggestion(placeId: 'p1', title: 'Turbah Mall, Turbah'),
      ]);
    });

    test('reads legacy predictions', () async {
      consumer.response = <String, dynamic>{
        'status': 'OK',
        'predictions': <dynamic>[
          <String, dynamic>{
            'place_id': 'p2',
            'description': 'Turbah Mall, Turbah',
            'structured_formatting': <String, dynamic>{
              'main_text': 'Turbah Mall',
              'secondary_text': 'Turbah',
            },
          },
          <String, dynamic>{'description': 'no id'},
        ],
      };

      expect(await source.autocomplete('tur'), const <PlaceSuggestion>[
        PlaceSuggestion(
          placeId: 'p2',
          title: 'Turbah Mall',
          subtitle: 'Turbah',
        ),
      ]);
    });

    test('no match is an empty list, in either shape', () async {
      consumer.response = <String, dynamic>{};
      expect(await source.autocomplete('zzz'), isEmpty);

      consumer.response = <String, dynamic>{
        'status': 'ZERO_RESULTS',
        'predictions': <dynamic>[],
      };
      expect(await source.autocomplete('zzz'), isEmpty);
    });

    test('Google refusing (HTTP 200 error body) throws', () async {
      consumer.response = _placesPermissionDenied;
      expect(source.autocomplete('tur'), throwsA(isA<ServerException>()));
    });

    test('a body that is not an object throws', () async {
      consumer.response = 'oops';
      expect(source.autocomplete('tur'), throwsA(isA<ServerException>()));
    });
  });

  group('placeDetails', () {
    test('sends the id as placeid and reads a Places (New) place', () async {
      consumer.response = <String, dynamic>{
        'location': <String, dynamic>{'latitude': 21.22, 'longitude': 41.64},
        'formattedAddress': 'King Abdulaziz Rd, Turbah',
        'displayName': <String, dynamic>{'text': 'Turbah Mall'},
      };

      expect(
        await source.placeDetails('p1'),
        const ResolvedPlace(point: _mall, address: 'King Abdulaziz Rd, Turbah'),
      );
      expect(consumer.lastPath, ApiEndpoints.placeDetails);
      expect(consumer.lastQuery, <String, dynamic>{'placeid': 'p1'});
    });

    test('uses the display name without a formatted address', () async {
      consumer.response = <String, dynamic>{
        'location': <String, dynamic>{'latitude': 21.22, 'longitude': 41.64},
        'displayName': <String, dynamic>{'text': 'Turbah Mall'},
      };

      expect(
        await source.placeDetails('p1'),
        const ResolvedPlace(point: _mall, address: 'Turbah Mall'),
      );
    });

    test('reads a legacy result', () async {
      consumer.response = <String, dynamic>{
        'status': 'OK',
        'result': <String, dynamic>{
          'geometry': <String, dynamic>{
            'location': <String, dynamic>{'lat': '21.22', 'lng': '41.64'},
          },
          'formatted_address': 'Turbah',
        },
      };

      expect(
        await source.placeDetails('p1'),
        const ResolvedPlace(point: _mall, address: 'Turbah'),
      );
    });

    test('a place without a location throws', () async {
      consumer.response = <String, dynamic>{'formattedAddress': 'Turbah'};
      expect(source.placeDetails('p1'), throwsA(isA<ServerException>()));
    });

    test('Google refusing throws', () async {
      consumer.response = _placesPermissionDenied;
      expect(source.placeDetails('p1'), throwsA(isA<ServerException>()));
    });
  });

  group('addressAt', () {
    test('sends lat / lng and reads the first formatted address', () async {
      consumer.response = <String, dynamic>{
        'status': 'OK',
        'results': <dynamic>[
          <String, dynamic>{'formatted_address': ''},
          <String, dynamic>{'formatted_address': 'Al Shifa, Turbah 29311'},
          <String, dynamic>{'formatted_address': 'Turbah'},
        ],
      };

      expect(await source.addressAt(_turbah), 'Al Shifa, Turbah 29311');
      expect(consumer.lastPath, ApiEndpoints.geocode);
      expect(consumer.lastQuery, <String, dynamic>{
        'lat': 21.2146,
        'lng': 41.633,
      });
    });

    test('no address at all throws — empty is no use either', () async {
      consumer.response = <String, dynamic>{
        'status': 'ZERO_RESULTS',
        'results': <dynamic>[],
      };
      expect(source.addressAt(_turbah), throwsA(isA<ServerException>()));
    });

    test('REQUEST_DENIED (the key not set) throws', () async {
      consumer.response = _geocodeRequestDenied;
      expect(source.addressAt(_turbah), throwsA(isA<ServerException>()));
    });
  });

  group('mapSearch', () {
    test('sends search_text to mapSearch endpoint and parses data rows', () async {
      consumer.response = <String, dynamic>{
        'data': <dynamic>[
          <String, dynamic>{
            'place_id': 'p1',
            'title': 'Turbah Mall',
            'address': 'King Abdulaziz Rd, Turbah',
            'full_text': 'Turbah Mall, King Abdulaziz Rd',
            'latitude': 21.22,
            'longitude': 41.64,
          },
        ],
      };

      expect(await source.mapSearch('turbah'), const <PlaceSuggestion>[
        PlaceSuggestion(
          placeId: 'p1',
          title: 'Turbah Mall',
          subtitle: 'King Abdulaziz Rd, Turbah',
          point: _mall,
        ),
      ]);
      expect(consumer.lastPath, ApiEndpoints.mapSearch);
      expect(consumer.lastQuery, <String, dynamic>{'search_text': 'turbah'});
    });

    test('title falls back to full_text when title is absent', () async {
      consumer.response = <String, dynamic>{
        'data': <dynamic>[
          <String, dynamic>{
            'place_id': 'p1',
            'full_text': 'Turbah Mall',
            'address': 'Turbah',
            'latitude': 21.22,
            'longitude': 41.64,
          },
        ],
      };

      expect(await source.mapSearch('turbah'), const <PlaceSuggestion>[
        PlaceSuggestion(
          placeId: 'p1',
          title: 'Turbah Mall',
          subtitle: 'Turbah',
          point: _mall,
        ),
      ]);
    });

    test('rows missing place_id are skipped', () async {
      consumer.response = <String, dynamic>{
        'data': <dynamic>[
          <String, dynamic>{
            'title': 'No ID Place',
            'latitude': 21.22,
            'longitude': 41.64,
          },
        ],
      };

      expect(await source.mapSearch('turbah'), isEmpty);
    });

    test('rows missing both title and full_text are skipped', () async {
      consumer.response = <String, dynamic>{
        'data': <dynamic>[
          <String, dynamic>{
            'place_id': 'p1',
            'latitude': 21.22,
            'longitude': 41.64,
          },
        ],
      };

      expect(await source.mapSearch('turbah'), isEmpty);
    });

    test('rows with invalid coordinates are skipped', () async {
      consumer.response = <String, dynamic>{
        'data': <dynamic>[
          <String, dynamic>{
            'place_id': 'p1',
            'title': 'No Coords',
          },
        ],
      };

      expect(await source.mapSearch('turbah'), isEmpty);
    });

    test('no data list in body throws ServerException', () async {
      consumer.response = <String, dynamic>{'other': 'stuff'};

      expect(source.mapSearch('turbah'), throwsA(isA<ServerException>()));
    });
  });

  group('route', () {
    test(
      'sends origin_* / destination_* and decodes a Routes polyline',
      () async {
        consumer.response = <String, dynamic>{
          'routes': <dynamic>[
            <String, dynamic>{
              'distanceMeters': 900,
              'polyline': <String, dynamic>{
                'encodedPolyline': r'_p~iF~ps|U_ulLnnqC_mqNvxq`@',
              },
            },
          ],
        };

        expect(await source.route(_turbah, _mall), const <GeoPoint>[
          GeoPoint(latitude: 38.5, longitude: -120.2),
          GeoPoint(latitude: 40.7, longitude: -120.95),
          GeoPoint(latitude: 43.252, longitude: -126.453),
        ]);
        expect(consumer.lastPath, ApiEndpoints.directions);
        expect(consumer.lastQuery, <String, dynamic>{
          'origin_lat': 21.2146,
          'origin_lng': 41.633,
          'destination_lat': 21.22,
          'destination_lng': 41.64,
        });
      },
    );

    test('reads a legacy overview polyline', () async {
      consumer.response = <String, dynamic>{
        'status': 'OK',
        'routes': <dynamic>[
          <String, dynamic>{
            'overview_polyline': <String, dynamic>{
              'points': r'_p~iF~ps|U_ulLnnqC',
            },
          },
        ],
      };

      expect(await source.route(_turbah, _mall), hasLength(2));
    });

    test('reads a GeoJSON line as [lng, lat] pairs', () async {
      consumer.response = <String, dynamic>{
        'routes': <dynamic>[
          <String, dynamic>{
            'polyline': <String, dynamic>{
              'geoJsonLinestring': <String, dynamic>{
                'coordinates': <dynamic>[
                  <dynamic>[41.633, 21.2146],
                  <dynamic>[41.64, 21.22],
                ],
              },
            },
          },
        ],
      };

      expect(await source.route(_turbah, _mall), const <GeoPoint>[
        _turbah,
        _mall,
      ]);
    });

    test('no route throws', () async {
      consumer.response = <String, dynamic>{'routes': <dynamic>[]};
      expect(source.route(_turbah, _mall), throwsA(isA<ServerException>()));

      consumer.response = <String, dynamic>{};
      expect(source.route(_turbah, _mall), throwsA(isA<ServerException>()));
    });

    test('a one-point route throws — there is no line to draw', () async {
      consumer.response = <String, dynamic>{
        'routes': <dynamic>[
          <String, dynamic>{
            'polyline': <String, dynamic>{'encodedPolyline': '_p~iF~ps|U'},
          },
        ],
      };
      expect(source.route(_turbah, _mall), throwsA(isA<ServerException>()));
    });

    test('a corrupt polyline throws a ServerException', () async {
      consumer.response = <String, dynamic>{
        'routes': <dynamic>[
          <String, dynamic>{
            'polyline': <String, dynamic>{'encodedPolyline': '_p~iF~ps|U_ulL'},
          },
        ],
      };
      expect(source.route(_turbah, _mall), throwsA(isA<ServerException>()));
    });

    test('the backend\'s own error body throws', () async {
      consumer.response = _directionsCurlError;
      expect(source.route(_turbah, _mall), throwsA(isA<ServerException>()));
    });
  });
}
