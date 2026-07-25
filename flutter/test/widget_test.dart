import 'package:flutter_test/flutter_test.dart';
import 'package:sammy_jewellers/data/models/soft_delete.dart';

void main() {
  test('productCodeFromDigits pads to SJ-######', () {
    expect(SoftDelete.productCodeFromDigits('123'), 'SJ-000123');
    expect(SoftDelete.productCodeFromDigits('SJ-45'), 'SJ-000045');
    expect(SoftDelete.productCodeFromDigits(''), '');
  });
}
