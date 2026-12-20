import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/theme/holiday_effects.dart';

void main(){
  test('seasonal window is December through January 6 inclusive',(){
    expect(HolidayEffects.isChristmas(DateTime(2026,11,30)),isFalse);
    expect(HolidayEffects.isChristmas(DateTime(2026,12,1)),isTrue);
    expect(HolidayEffects.isChristmas(DateTime(2027,1,6)),isTrue);
    expect(HolidayEffects.isChristmas(DateTime(2027,1,7)),isFalse);
    expect(HolidayEffects.active(HolidayMode.off,DateTime(2026,12,20)),isFalse);
    expect(HolidayEffects.active(HolidayMode.on,DateTime(2027,7,1)),isTrue);
    expect(HolidayEffects.active(null,DateTime(2026,12,20)),isFalse);
  });
}
