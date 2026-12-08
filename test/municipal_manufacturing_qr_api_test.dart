import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muncipal_operator_apk/services/municipal_api.dart';

void main() {
  late HttpServer server;
  late StreamSubscription<HttpRequest> subscription;
  late MunicipalApi api;
  final requests = <Map<String, dynamic>>[];

  setUp(() async {
    requests.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    subscription = server.listen((request) async {
      final bodyText = await utf8.decoder.bind(request).join();
      requests.add({
        'method': request.method,
        'path': request.uri.path,
        'authorization': request.headers.value(HttpHeaders.authorizationHeader),
        'body': bodyText.isEmpty ? null : jsonDecode(bodyText),
      });

      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/v1/municipal/auth/verify-otp') {
        request.response.write(jsonEncode({'access_token': 'operator-test-token'}));
      } else if (request.uri.path.contains('/manufacturing-qr/scan-preview/')) {
        request.response.write(jsonEncode({
          'device_id': 'ORB-DEVICE-001',
          'serial_number': 'ORB-SN-001',
          'valve_id': 'ORB-VLV-00000001',
          'transport_type': 'LORA',
          'eol_status': 'PASS',
          'office_approval_status': 'APPROVED',
        }));
      } else {
        request.response.write(jsonEncode({'valve_id': 'ORB-VLV-00000001'}));
      }
      await request.response.close();
    });
    api = MunicipalApi(baseUrl: 'http://127.0.0.1:${server.port}');
  });

  tearDown(() async {
    api.close();
    await subscription.cancel();
    await server.close(force: true);
  });

  test('manufacturing QR preview uses authenticated official endpoint', () async {
    await api.verifyOtp('+910000000000', '123456');
    final result = await api.scanManufacturingQrPreview(
      'ORB-MFG:1:${'a' * 32}',
    );

    expect(result['device_id'], 'ORB-DEVICE-001');
    expect(result['office_approval_status'], 'APPROVED');
    expect(requests.last['method'], 'GET');
    expect(
      requests.last['path'],
      '/api/v1/municipal/valves/manufacturing-qr/scan-preview/ORB-MFG%3A1%3A${'a' * 32}',
    );
    expect(requests.last['authorization'], 'Bearer operator-test-token');
  });

  test('manufacturing QR placement sends only server-resolved identity token', () async {
    await api.verifyOtp('+910000000000', '123456');
    await api.registerManufacturingQrPlacement(
      qrPayload: 'ORB-MFG:1:${'b' * 32}',
      wardId: 'WARD-01',
      zoneId: 'ZONE-01',
      latitude: 13.3409,
      longitude: 74.7421,
      valveType: 'MAIN',
      ohtId: 'OHT-001',
    );

    final placement = requests.last;
    expect(placement['method'], 'POST');
    expect(
      placement['path'],
      '/api/v1/municipal/valves/manufacturing-qr/register-placement',
    );
    expect(placement['authorization'], 'Bearer operator-test-token');
    expect(placement['body'], {
      'qr_payload': 'ORB-MFG:1:${'b' * 32}',
      'ward_id': 'WARD-01',
      'zone_id': 'ZONE-01',
      'valve_type': 'MAIN',
      'oht_id': 'OHT-001',
      'latitude': 13.3409,
      'longitude': 74.7421,
    });
  });

  test('manufacturing QR placement rejects unsupported valve type locally', () async {
    await api.verifyOtp('+910000000000', '123456');
    await expectLater(
      api.registerManufacturingQrPlacement(
        qrPayload: 'ORB-MFG:1:${'c' * 32}',
        wardId: 'WARD-01',
        zoneId: 'ZONE-01',
        latitude: 13.34,
        longitude: 74.74,
        valveType: 'UNKNOWN',
      ),
      throwsArgumentError,
    );
    expect(
      requests.where((item) =>
          item['path'] == '/api/v1/municipal/valves/manufacturing-qr/register-placement'),
      isEmpty,
    );
  });
  test('MAIN manufacturing QR placement requires OHT before network call', () async {
    await api.verifyOtp('+910000000000', '123456');
    await expectLater(
      api.registerManufacturingQrPlacement(
        qrPayload: 'ORB-MFG:1:${'d' * 32}',
        wardId: 'WARD-01',
        zoneId: 'ZONE-01',
        latitude: 13.34,
        longitude: 74.74,
        valveType: 'MAIN',
      ),
      throwsArgumentError,
    );
    expect(
      requests.where((item) =>
          item['path'] == '/api/v1/municipal/valves/manufacturing-qr/register-placement'),
      isEmpty,
    );
  });

  test('DISTRIBUTION manufacturing QR placement omits OHT assignment', () async {
    await api.verifyOtp('+910000000000', '123456');
    await api.registerManufacturingQrPlacement(
      qrPayload: 'ORB-MFG:1:${'e' * 32}',
      wardId: 'WARD-01',
      zoneId: 'ZONE-01',
      latitude: 13.34,
      longitude: 74.74,
      valveType: 'DISTRIBUTION',
    );
    final placement = requests.last;
    expect(placement['path'], '/api/v1/municipal/valves/manufacturing-qr/register-placement');
    expect((placement['body'] as Map).containsKey('oht_id'), isFalse);
  });

}
