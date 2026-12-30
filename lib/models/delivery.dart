/// A delivery as the rider app sees it.
///
/// Two shapes come back from the backend for the same row: the pool version
/// withholds the customer's street address and phone until the job is
/// accepted. One class covers both, with the protected fields simply null
/// before acceptance -- so a screen that shouldn't show them cannot, because
/// it hasn't been given them.
class Delivery {
  final int id;
  final int orderId;
  final String reference;

  /// What the food is, e.g. "Egusi Soup and 2 more".
  ///
  /// The reference identifies the order to us; it tells the rider nothing.
  /// Shown in its place everywhere, with the reference kept for support.
  final String? contents;

  final String status;
  final String? deliveryArea;
  final int itemCount;
  final String? total;

  // Null until this rider is carrying the job.
  final String? customerName;
  final String? customerPhone;
  final String? deliveryAddress;
  final double? latitude;
  final double? longitude;
  final List<DeliveryItem> items;

  final double? distanceKm;

  /// Travel estimate for [distanceKm]. Straight-line, so it is labelled as
  /// an estimate and never presented as a routed time.
  final int? etaMinutes;

  /// When the delivery is due. Set once by the server at acceptance.
  ///
  /// The countdown subtracts from this rather than ticking a stored number
  /// down, which is what lets it survive the app being killed: there is no
  /// local state to lose, so reopening cannot restart or extend it.
  final DateTime? deliverBy;

  final DateTime? assignedAt;
  final DateTime? dispatchedAt;
  final DateTime? deliveredAt;
  final String? failureReason;
  final String? note;

  const Delivery({
    required this.id,
    required this.orderId,
    required this.reference,
    this.contents,
    required this.status,
    this.deliveryArea,
    this.itemCount = 0,
    this.total,
    this.customerName,
    this.customerPhone,
    this.deliveryAddress,
    this.latitude,
    this.longitude,
    this.items = const [],
    this.distanceKm,
    this.etaMinutes,
    this.deliverBy,
    this.assignedAt,
    this.dispatchedAt,
    this.deliveredAt,
    this.failureReason,
    this.note,
  });

  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  static DateTime? _toDate(dynamic v) {
    if (v == null) return null;
    // The API sends UTC; without toLocal() every timestamp in the app is an
    // hour out in Lagos.
    return DateTime.tryParse(v.toString())?.toLocal();
  }

  factory Delivery.fromJson(Map<String, dynamic> json) => Delivery(
        id: json['id'] as int,
        orderId: (json['order_id'] ?? 0) as int,
        reference: (json['reference'] ?? '').toString(),
        contents: (json['contents'] as String?)?.trim().isEmpty == true
            ? null
            : json['contents'] as String?,
        status: (json['status'] ?? '').toString(),
        deliveryArea: json['delivery_area'] as String?,
        itemCount: (json['item_count'] ?? 0) as int,
        total: json['total']?.toString(),
        customerName: json['customer_name'] as String?,
        customerPhone: json['customer_phone'] as String?,
        deliveryAddress: json['delivery_address'] as String?,
        latitude: _toDouble(json['latitude']),
        longitude: _toDouble(json['longitude']),
        items: ((json['items'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DeliveryItem.fromJson)
            .toList(),
        distanceKm: _toDouble(json['distance_km']),
        etaMinutes: (json['eta_minutes'] as num?)?.round(),
        deliverBy: _toDate(json['deliver_by']),
        assignedAt: _toDate(json['assigned_at']),
        dispatchedAt: _toDate(json['dispatched_at']),
        deliveredAt: _toDate(json['delivered_at']),
        failureReason: json['failure_reason'] as String?,
        note: json['note'] as String?,
      );

  /// What to put on screen as the job's name.
  ///
  /// Falls back to the reference only when the order has nothing nameable
  /// in it, which is better than an empty heading.
  String get title => contents ?? 'Order #$reference';

  /// "3.2 km · about 11 min", or whichever half we actually know.
  String? get distanceSummary {
    final parts = <String>[
      if (distanceKm != null) '${distanceKm!.toStringAsFixed(1)} km',
      if (etaMinutes != null) 'about $etaMinutes min',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  bool get isAssigned => status == 'assigned';
  bool get isInTransit => status == 'in_transit';
  bool get isFinished => status == 'delivered' || status == 'failed';

  /// What the rider should do next, as a sentence rather than a status code.
  String get nextAction {
    if (isAssigned) return 'Collect from the hub';
    if (isInTransit) return 'Deliver to the customer';
    if (status == 'delivered') return 'Delivered';
    if (status == 'failed') return 'Could not be delivered';
    return 'Waiting';
  }
}

class DeliveryItem {
  final String name;
  final String quantity;
  final String unit;

  const DeliveryItem(
      {required this.name, required this.quantity, this.unit = ''});

  factory DeliveryItem.fromJson(Map<String, dynamic> json) => DeliveryItem(
        name: (json['name'] ?? 'Item').toString(),
        quantity: (json['quantity'] ?? '').toString(),
        unit: (json['unit'] ?? '').toString(),
      );

  String get measure =>
      unit.isEmpty ? quantity : '$quantity $unit';
}

class RiderProfile {
  final String name;
  final String? phoneNumber;
  final String email;
  final bool isVerified;
  final bool isOnline;
  final String vehicleType;

  const RiderProfile({
    required this.name,
    this.phoneNumber,
    required this.email,
    required this.isVerified,
    required this.isOnline,
    required this.vehicleType,
  });

  factory RiderProfile.fromJson(Map<String, dynamic> json) => RiderProfile(
        name: (json['name'] ?? '').toString().trim(),
        phoneNumber: json['phone_number'] as String?,
        email: (json['email'] ?? '').toString(),
        isVerified: json['is_verified'] == true,
        isOnline: json['is_online'] == true,
        vehicleType: (json['vehicle_type'] ?? 'motorcycle').toString(),
      );
}

/// Everything the home screen needs, from one call.
class RiderSnapshot {
  final RiderProfile profile;
  final Delivery? activeDelivery;
  final int availableCount;
  final bool canAccept;
  final String? blockedReason;

  const RiderSnapshot({
    required this.profile,
    this.activeDelivery,
    this.availableCount = 0,
    this.canAccept = false,
    this.blockedReason,
  });

  factory RiderSnapshot.fromJson(Map<String, dynamic> json) => RiderSnapshot(
        profile: RiderProfile.fromJson(
            (json['profile'] as Map).cast<String, dynamic>()),
        activeDelivery: json['active_delivery'] == null
            ? null
            : Delivery.fromJson(
                (json['active_delivery'] as Map).cast<String, dynamic>()),
        availableCount: (json['available_count'] ?? 0) as int,
        canAccept: json['can_accept'] == true,
        blockedReason: json['blocked_reason'] as String?,
      );
}
