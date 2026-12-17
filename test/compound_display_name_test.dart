import 'package:aqar_user/core/utils/compound_display_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keeps compound Arabic names spaced and as one unit', () {
    expect(CompoundDisplayName.normalize('ام امير'), 'أم امير');
    expect(CompoundDisplayName.normalize('امامير'), 'أم امير');
    expect(CompoundDisplayName.normalize('امير'), 'امير');
    expect(CompoundDisplayName.normalize('اماني'), 'اماني');
    expect(CompoundDisplayName.normalize('اميرة'), 'اميرة');
    expect(CompoundDisplayName.normalize('ابو حيه'), 'أبو حيه');
    expect(CompoundDisplayName.normalize('ابوحيه'), 'أبو حيه');
    expect(CompoundDisplayName.normalize('ال ابوحيه'), 'ال أبو حيه');
    expect(CompoundDisplayName.normalize('ال ابو حيه'), 'ال أبو حيه');
    expect(CompoundDisplayName.normalize('عبدالله'), 'عبد الله');
    expect(CompoundDisplayName.normalize('آل سعود'), 'آل سعود');

    final units = CompoundDisplayName.units(
      'محمد بن عبدالله ابوحيه السعد',
    );
    expect(units, ['محمد', 'بن عبد الله', 'أبو حيه', 'السعد']);
    expect(
      CompoundDisplayName.forToolbar(
        'محمد بن عبدالله ابوحيه السعد',
        compact: true,
      ),
      'محمد السعد',
    );
    expect(
      CompoundDisplayName.forToolbar(
        'محمد ام امير ابو حيه السعد',
        compact: false,
        medium: true,
      ),
      'محمد أم امير السعد',
    );
  });
}
