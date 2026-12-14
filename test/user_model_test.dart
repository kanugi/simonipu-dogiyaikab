import 'package:flutter_test/flutter_test.dart';
import 'package:simonipu/data/models/user_model.dart';

void main() {
  group('UserModel serialization & role flags', () {
    test('toJson and fromJson round-trip preserves status and canWrite', () {
      final surveyor = UserModel.fromJson({
        'id': 12,
        'nama': 'Petugas Lapangan',
        'username': 'surveyor1',
        'status': 4,
        'source': 'user',
        'id_rekanan': 0,
        'can_write': true,
        'can_verify': false,
      });

      final roundTrip = UserModel.fromJson(surveyor.toJson());
      expect(roundTrip.status, 4);
      expect(roundTrip.canWrite, isTrue);
      expect(roundTrip.canVerify, isFalse);

      final auditor = UserModel.fromJson({
        'id': 99,
        'nama': 'Auditor Inspektorat',
        'username': 'auditor1',
        'status': 6,
        'source': 'user',
        'id_rekanan': 0,
        'can_write': false,
        'can_verify': false,
      });

      final auditorRoundTrip = UserModel.fromJson(auditor.toJson());
      expect(auditorRoundTrip.status, 6);
      expect(auditorRoundTrip.canWrite, isFalse);
    });
  });
}
