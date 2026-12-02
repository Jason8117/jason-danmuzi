// SPEC-INTG-001 AC-011: map links for three apps, percent-encoded, Kakao place id only from Kakao.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

void main() {
  const name = '강남 미용실 & 네일';
  const address = '서울 강남구 테헤란로 1';
  final encoded = Uri.encodeComponent('$name $address');

  test('encoding keeps & and # out of the query', () {
    expect(encoded, contains('%26'));
    expect(Uri.encodeComponent('a#b'), 'a%23b');
  });

  group('mapLinkFor', () {
    test('kakao with a place id', () {
      expect(
        mapLinkFor(
          MapApp.kakao,
          name: name,
          address: address,
          kakaoPlaceId: '26338954',
          platform: MapPlatform.android,
        ).toString(),
        'https://map.kakao.com/link/map/26338954',
      );
    });
    test('kakao without an id searches by name and address', () {
      expect(
        mapLinkFor(
          MapApp.kakao,
          name: name,
          address: address,
          platform: MapPlatform.ios,
        ).toString(),
        'https://map.kakao.com/link/search/$encoded',
      );
    });
    test('google', () {
      expect(
        mapLinkFor(
          MapApp.google,
          name: name,
          address: address,
          kakaoPlaceId: '26338954',
          platform: MapPlatform.ios,
        ).toString(),
        'https://www.google.com/maps/search/?api=1&query=$encoded',
      );
    });
    test(
      'device: Apple Maps on iOS, geo: on Android, Google web on the web',
      () {
        expect(
          mapLinkFor(
            MapApp.device,
            name: name,
            address: address,
            platform: MapPlatform.ios,
          ).toString(),
          'https://maps.apple.com/?q=$encoded',
        );
        expect(
          mapLinkFor(
            MapApp.device,
            name: name,
            address: address,
            platform: MapPlatform.android,
          ).toString(),
          'geo:0,0?q=$encoded',
        );
        expect(
          mapLinkFor(
            MapApp.device,
            name: name,
            address: address,
            platform: MapPlatform.web,
          ).toString(),
          'https://www.google.com/maps/search/?api=1&query=$encoded',
        );
      },
    );
    test('no address: the name alone', () {
      expect(
        mapLinkFor(
          MapApp.google,
          name: '라 파스타',
          platform: MapPlatform.web,
        ).toString(),
        'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent('라 파스타')}',
      );
    });
    test('blank place id is not used', () {
      expect(
        mapLinkFor(
          MapApp.kakao,
          name: name,
          kakaoPlaceId: ' ',
          platform: MapPlatform.web,
        ).toString(),
        'https://map.kakao.com/link/search/${Uri.encodeComponent(name)}',
      );
    });
  });

  test(
    'webMapLinkFor is the Google web link (fallback when an app does not open)',
    () {
      expect(
        webMapLinkFor(name: name, address: address).toString(),
        'https://www.google.com/maps/search/?api=1&query=$encoded',
      );
    },
  );

  test('kakaoPlaceIdFor uses the id only for Kakao results', () {
    const place = Place(id: '26338954', name: name);
    expect(kakaoPlaceIdFor(place, PlaceSearchSource.kakao), '26338954');
    expect(kakaoPlaceIdFor(place, PlaceSearchSource.simulated), isNull);
    expect(kakaoPlaceIdFor(place, PlaceSearchSource.unknown), isNull);
  });

  test('MapApp reads the stored value, default kakao', () {
    expect(MapApp.parse('google'), MapApp.google);
    expect(MapApp.parse(null), MapApp.kakao);
    expect(MapApp.parse('odd'), MapApp.kakao);
    expect(MapApp.values.map((a) => a.label), ['카카오맵', 'Google 지도', '기기 지도']);
  });
}
