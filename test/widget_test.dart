import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ryda/models/delivery.dart';

void main() {
  group('Delivery parsing', () {
    test('pool payload leaves customer details null', () {
      // The backend withholds these until the job is accepted; the model
      // must not invent them.
      final delivery = Delivery.fromJson(const {
        'id': 1,
        'order_id': 9,
        'reference': 'JM-1',
        'status': 'available',
        'delivery_area': 'Uyo',
        'item_count': 3,
      });
      expect(delivery.deliveryAddress, isNull);
      expect(delivery.customerPhone, isNull);
      expect(delivery.deliveryArea, 'Uyo');
      expect(delivery.itemCount, 3);
    });

    test('timestamps are converted to local time', () {
      final delivery = Delivery.fromJson(const {
        'id': 1,
        'order_id': 9,
        'reference': 'JM-1',
        'status': 'assigned',
        'assigned_at': '2026-01-01T10:00:00Z',
      });
      expect(delivery.assignedAt!.isUtc, isFalse);
    });

    test('nextAction describes the stage in words', () {
      Delivery at(String status) => Delivery.fromJson({
            'id': 1,
            'order_id': 1,
            'reference': 'R',
            'status': status,
          });
      expect(at('assigned').nextAction, 'Collect from the hub');
      expect(at('in_transit').nextAction, 'Deliver to the customer');
      expect(at('delivered').isFinished, isTrue);
      expect(at('failed').isFinished, isTrue);
    });
  });

  testWidgets('theme builds', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    expect(find.byType(Scaffold), findsOneWidget);
  });
}
