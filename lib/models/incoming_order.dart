/// An order a rider can watch, but cannot yet take.
///
/// Deliberately a separate class from [Delivery]: there is no delivery row
/// behind this yet, and nothing here is actionable. Keeping them apart means
/// a screen handed an [IncomingOrder] has no accept/pickup/deliver methods
/// available to call by mistake.
///
/// Carries no street address or phone -- the backend withholds those until a
/// rider is actually carrying the job, exactly as it does for the pool.
class IncomingOrder {
  final int orderId;
  final String reference;

  /// What the food is. The reference means nothing to a rider.
  final String? contents;

  /// Plain words from the backend ("Vendors shopping"), not a raw status.
  final String stage;
  final String? deliveryArea;
  final int itemCount;
  final String? total;

  /// When the customer placed it. Always present -- this is what the rider
  /// sees before any vendor has committed to a time.
  final DateTime? placedAt;

  /// When the goods should be at the hub, including the delay buffer.
  /// Null until a vendor has accepted something; there is no honest
  /// estimate before that.
  final DateTime? readyEstimateAt;

  String get title => contents ?? 'Order #$reference';

  const IncomingOrder({
    required this.orderId,
    required this.reference,
    this.contents,
    required this.stage,
    this.deliveryArea,
    this.itemCount = 0,
    this.total,
    this.placedAt,
    this.readyEstimateAt,
  });

  /// DateTime.parse yields UTC for an ISO string with an offset, so every
  /// timestamp is converted to local time here rather than at each call
  /// site -- a countdown rendered in UTC is off by an hour in Lagos.
  static DateTime? _date(dynamic value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value.toString());
    return parsed?.toLocal();
  }

  factory IncomingOrder.fromJson(Map<String, dynamic> json) => IncomingOrder(
        orderId: (json['order_id'] as num?)?.toInt() ?? 0,
        reference: json['reference']?.toString() ?? '',
        contents: (json['contents'] as String?)?.trim().isEmpty == true
            ? null
            : json['contents'] as String?,
        stage: json['stage']?.toString() ?? '',
        deliveryArea: json['delivery_area']?.toString(),
        itemCount: (json['item_count'] as num?)?.toInt() ?? 0,
        total: json['total']?.toString(),
        placedAt: _date(json['placed_at']),
        readyEstimateAt: _date(json['ready_estimate_at']),
      );

  /// How long until the goods are expected at the hub. Negative once the
  /// estimate has passed, which the UI shows as "due now" rather than a
  /// countdown running backwards.
  Duration? get timeUntilReady {
    final ready = readyEstimateAt;
    if (ready == null) return null;
    return ready.difference(DateTime.now());
  }

  bool get isOverdue {
    final remaining = timeUntilReady;
    return remaining != null && remaining.isNegative;
  }
}
