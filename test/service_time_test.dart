import 'package:flutter_test/flutter_test.dart';
import 'package:lbc_harbor_connect/models/services_setup.dart';

void main() {
  const expectedTimes = {
    '7:00p': (hour: 19, minute: 0),
    '7:00 pm': (hour: 19, minute: 0),
    '7:00 PM': (hour: 19, minute: 0),
    '7:30 p.m.': (hour: 19, minute: 30),
    '7 PM': (hour: 19, minute: 0),
    '19:00': (hour: 19, minute: 0),
    '10:00a': (hour: 10, minute: 0),
    '10:45 AM': (hour: 10, minute: 45),
    '9:30': (hour: 9, minute: 30),
    '12:00p': (hour: 12, minute: 0),
    '12:00 PM': (hour: 12, minute: 0),
    '12:15 am': (hour: 0, minute: 15),
    '7:00 and 9:00': (hour: 7, minute: 0),
    'TBD': (hour: 0, minute: 0),
  };

  for (final entry in expectedTimes.entries) {
    test('reads service time "${entry.key}"', () {
      final serviceType = ServiceType(
        serviceName: 'Test',
        dayOfTheWeek: 'Sunday',
        serviceTime: entry.key,
      );
      expect(serviceType.startTime, entry.value);
    });
  }
}
