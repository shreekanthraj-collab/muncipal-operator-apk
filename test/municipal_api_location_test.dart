import 'package:flutter_test/flutter_test.dart';
import 'package:muncipal_operator_apk/services/municipal_api.dart';

void main() {
  group('MunicipalValve location contract', () {
    test('parses MAIN valve with ward, zone, GPS and transport identity', () {
      final valve = MunicipalValve.fromJson({
        'valve_id': 'VALVE-MAIN-01',
        'ward_id': 'WARD-01',
        'zone_id': 'ZONE-02',
        'valve_type': 'MAIN',
        'latitude': 13.3409,
        'longitude': 74.7421,
        'transport': 'GSM',
        'device_id': 'ESP32-001',
        'status': 'ACTIVE',
      });

      expect(valve.valveId, 'VALVE-MAIN-01');
      expect(valve.wardId, 'WARD-01');
      expect(valve.zoneId, 'ZONE-02');
      expect(valve.valveType, 'MAIN');
      expect(valve.latitude, 13.3409);
      expect(valve.longitude, 74.7421);
      expect(valve.transport, 'GSM');
      expect(valve.deviceId, 'ESP32-001');
      expect(valve.hasCoordinates, isTrue);
    });

    test('parses DISTRIBUTION valve type without changing GPS or ward-zone data', () {
      final valve = MunicipalValve.fromJson({
        'id': 'VALVE-DIST-01',
        'ward': 'WARD-03',
        'zone': 'ZONE-04',
        'valve_type': 'DISTRIBUTION',
        'latitude': '13.35',
        'longitude': '74.75',
        'valve_transport': 'LORA',
      });

      expect(valve.valveId, 'VALVE-DIST-01');
      expect(valve.wardId, 'WARD-03');
      expect(valve.zoneId, 'ZONE-04');
      expect(valve.valveType, 'DISTRIBUTION');
      expect(valve.transport, 'LORA');
      expect(valve.hasCoordinates, isTrue);
    });

    test('legacy server records default to DISTRIBUTION', () {
      final valve = MunicipalValve.fromJson({
        'valve_id': 'VALVE-LEGACY-01',
        'ward_id': 'WARD-01',
        'zone_id': 'ZONE-01',
      });

      expect(valve.valveType, 'DISTRIBUTION');
      expect(valve.hasCoordinates, isFalse);
    });
  });

  group('Municipal OHT contract', () {
    test('parses active OHT records and ignores entries without an OHT ID', () {
      final ohts = MunicipalApi.parseActiveOhts([
        {
          'oht_id': 'oht-1',
          'oht_name': 'North Tank',
          'ward_id': 'WARD-01',
          'zone_id': 'ZONE-02',
        },
        {'oht_name': 'Invalid record'},
      ]);

      expect(ohts, hasLength(1));
      expect(ohts.single['oht_id'], 'oht-1');
      expect(ohts.single['ward_id'], 'WARD-01');
      expect(ohts.single['zone_id'], 'ZONE-02');
    });

    test('rejects an unexpected OHT response shape', () {
      expect(() => MunicipalApi.parseActiveOhts({'items': []}),
          throwsA(isA<ApiException>()));
    });

    test('requires an OHT for MAIN valves', () {
      expect(
        () => MunicipalApi.validateOhtAssignment(valveType: 'MAIN', ohtId: null),
        throwsArgumentError,
      );
    });

    test('does not allow OHT assignment for DISTRIBUTION valves', () {
      expect(
        () => MunicipalApi.validateOhtAssignment(
            valveType: 'DISTRIBUTION', ohtId: 'oht-1'),
        throwsArgumentError,
      );
    });

    test('allows DISTRIBUTION valves without an OHT', () {
      expect(
        () => MunicipalApi.validateOhtAssignment(
            valveType: 'DISTRIBUTION', ohtId: null),
        returnsNormally,
      );
    });

    test('allows MAIN valves with an OHT selection', () {
      expect(
        () => MunicipalApi.validateOhtAssignment(
            valveType: 'MAIN', ohtId: 'oht-1'),
        returnsNormally,
      );
    });
  });
}
