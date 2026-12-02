import '../models/place_models.dart' show Place, PlaceSearchSource;

/// The map app the user picked (OD-8 (A): Kakao Map by default). [label] is what the picker shows.
enum MapApp {
  kakao('카카오맵'),
  google('Google 지도'),
  device('기기 지도');

  const MapApp(this.label);
  final String label;

  static MapApp parse(String? value) =>
      values.firstWhere((app) => app.name == value, orElse: () => kakao);
}

enum MapPlatform { ios, android, web }

String _query(String name, String? address) => Uri.encodeComponent(
  [
    name,
    if (address != null && address.trim().isNotEmpty) address.trim(),
  ].join(' '),
);

/// The Google Maps search link; needs no API key (research R5). Also the fallback when an app link does not open.
Uri webMapLinkFor({required String name, String? address}) => Uri.parse(
  'https://www.google.com/maps/search/?api=1&query=${_query(name, address)}',
);

// @MX:NOTE: [AUTO] REQ-011: links only, no API key and no location. The Apple Maps and geo: forms are unverified (research R5).
/// A link that opens [name] in [app]. [kakaoPlaceId] is used only by Kakao Map and only when not blank.
Uri mapLinkFor(
  MapApp app, {
  required String name,
  String? address,
  String? kakaoPlaceId,
  required MapPlatform platform,
}) {
  final query = _query(name, address);
  switch (app) {
    case MapApp.kakao:
      final id = kakaoPlaceId?.trim();
      return id != null && id.isNotEmpty
          ? Uri.parse(
              'https://map.kakao.com/link/map/${Uri.encodeComponent(id)}',
            )
          : Uri.parse('https://map.kakao.com/link/search/$query');
    case MapApp.google:
      return webMapLinkFor(name: name, address: address);
    case MapApp.device:
      return switch (platform) {
        MapPlatform.ios => Uri.parse('https://maps.apple.com/?q=$query'),
        MapPlatform.android => Uri.parse('geo:0,0?q=$query'),
        MapPlatform.web => webMapLinkFor(name: name, address: address),
      };
  }
}

/// The place's id is a Kakao place id only when the search result came from Kakao (design §3.3).
String? kakaoPlaceIdFor(Place place, PlaceSearchSource source) =>
    source == PlaceSearchSource.kakao ? place.id : null;
