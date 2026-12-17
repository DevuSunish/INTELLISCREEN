import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/assessment_content.dart';

void main() {
  test('the age picks the question group', () {
    expect(
      {for (var age = 4; age <= 16; age++) age: ageGroupForAge(age)},
      {
        4: null,
        5: '5-7',
        6: '5-7',
        7: '5-7',
        8: '8-10',
        9: '8-10',
        10: '8-10',
        11: '11-13',
        12: '11-13',
        13: '11-13',
        14: '14-15',
        15: '14-15',
        16: null,
      },
    );
    expect(ageGroupForAge(null), isNull);
  });
}
