/// Where a rider's application stands, as the backend reports it.
///
/// A rider can sign in before approval and see this screen -- that is the
/// whole point: a rejected document is something they can replace
/// themselves, and making them phone the office for it wastes a day on
/// both sides.
class OnboardingStatus {
  /// draft | submitted | approved | rejected | suspended
  final String status;
  final bool isVerified;
  final String? rejectionReason;
  final DateTime? submittedAt;

  /// Details still blank, as backend field names.
  final List<String> missingFields;

  /// Document kinds never uploaded.
  final List<String> missingDocuments;

  /// The backend's own verdict on whether Submit should be enabled --
  /// trusted over re-deriving it here, so the button and the endpoint
  /// cannot disagree.
  final bool canSubmit;

  final List<OnboardingDocument> documents;

  /// What the rider already entered, so the form can come up filled in
  /// rather than blank. Empty on a brand-new application.
  final Map<String, dynamic> details;

  const OnboardingStatus({
    required this.status,
    required this.isVerified,
    required this.canSubmit,
    this.rejectionReason,
    this.submittedAt,
    this.missingFields = const [],
    this.missingDocuments = const [],
    this.documents = const [],
    this.details = const {},
  });

  bool get isApproved => status == 'approved';
  bool get isUnderReview => status == 'submitted';
  bool get isRejected => status == 'rejected';
  bool get isSuspended => status == 'suspended';

  /// Anything the rider still has to do themselves.
  bool get needsWork => status == 'draft' || isRejected;

  static DateTime? _date(dynamic v) =>
      v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

  factory OnboardingStatus.fromJson(Map<String, dynamic> json) =>
      OnboardingStatus(
        status: json['status']?.toString() ?? 'draft',
        isVerified: json['is_verified'] == true,
        canSubmit: json['can_submit'] == true,
        rejectionReason: json['rejection_reason']?.toString(),
        submittedAt: _date(json['submitted_at']),
        missingFields: ((json['missing_fields'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        missingDocuments: ((json['missing_documents'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        documents: ((json['documents'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(OnboardingDocument.fromJson)
            .toList(),
        details: (json['details'] as Map?)?.cast<String, dynamic>() ?? const {},
      );
}

/// One uploaded file within a credential.
class OnboardingFile {
  final int id;
  final String? url;
  final String? status;
  final String? rejectionReason;

  const OnboardingFile(
      {required this.id, this.url, this.status, this.rejectionReason});

  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';

  factory OnboardingFile.fromJson(Map<String, dynamic> json) => OnboardingFile(
        id: int.tryParse('${json['id']}') ?? 0,
        url: json['url']?.toString(),
        status: json['status']?.toString(),
        rejectionReason: json['rejection_reason']?.toString(),
      );
}

class OnboardingDocument {
  final String kind;
  final String label;
  final bool uploaded;

  /// null until uploaded, then pending | approved | rejected. For a
  /// multi-file credential this is the worst of its files, since that is
  /// the one the rider has to do something about.
  final String? status;
  final String? rejectionReason;

  /// True for credentials that are a bundle -- vehicle papers.
  final bool multiple;
  final int maxFiles;

  /// Every file under this credential, so they can be previewed.
  final List<OnboardingFile> files;

  const OnboardingDocument({
    required this.kind,
    required this.label,
    required this.uploaded,
    this.status,
    this.rejectionReason,
    this.multiple = false,
    this.maxFiles = 1,
    this.files = const [],
  });

  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';

  /// The rider has to act on this one.
  bool get needsUpload => !uploaded || isRejected;

  /// Whether another file may be added.
  bool get canAddMore => multiple && files.length < maxFiles;

  factory OnboardingDocument.fromJson(Map<String, dynamic> json) =>
      OnboardingDocument(
        kind: json['kind']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        uploaded: json['uploaded'] == true,
        status: json['status']?.toString(),
        rejectionReason: json['rejection_reason']?.toString(),
        multiple: json['multiple'] == true,
        maxFiles: int.tryParse('${json['max_files']}') ?? 1,
        files: ((json['files'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => OnboardingFile.fromJson(e.cast<String, dynamic>()))
            .toList(),
      );
}


/// A state or LGA the rider picks from. Both endpoints return {id, name},
/// so one shape covers them.
class GeoOption {
  final int id;
  final String name;

  const GeoOption({required this.id, required this.name});

  factory GeoOption.fromJson(Map<String, dynamic> json) => GeoOption(
        id: int.tryParse('${json['id']}') ?? 0,
        name: json['name']?.toString() ?? '',
      );

  /// DropdownButton compares by equality, not identity: a freshly decoded
  /// option has to match the selected one or the menu resets itself.
  @override
  bool operator ==(Object other) => other is GeoOption && other.id == id;

  @override
  int get hashCode => id;
}
