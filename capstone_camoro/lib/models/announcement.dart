enum AnnouncementAudience {
  everyone('For everyone', 'For everyone'),
  cea('CEA', 'College of Engineering and Architecture'),
  cmba('CMBA', 'College of Management, Business & Accountancy'),
  caseCollege('CASE', 'College of Arts, Sciences, & Education'),
  cnahs('CNAHS', 'College of Nursing & Allied Health Sciences'),
  ccs('CCS', 'College of Computer Studies'),
  ccj('CCJ', 'College of Criminal Justice'),
  basicEducation('Basic Education', 'Basic Education (SHS and under)');

  const AnnouncementAudience(this.label, this.fullName);

  final String label;
  final String fullName;
}

class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.description,
    required this.audience,
    required this.createdAt,
    this.updatedAt,
    this.scheduledFor,
    this.publishedAt,
    this.archivedAt,
    this.firebaseKey,
  });

  final int id;
  final String title;
  final String description;
  final AnnouncementAudience audience;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? scheduledFor;
  final DateTime? publishedAt;
  final DateTime? archivedAt;
  final String? firebaseKey;

  bool get isArchived => archivedAt != null;
  bool get isScheduled => scheduledFor != null && !isArchived;
  DateTime get displayDate => scheduledFor ?? publishedAt ?? createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'audience': audience.name,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt?.toIso8601String(),
    'scheduledFor': scheduledFor?.toIso8601String(),
    'publishedAt': publishedAt?.toIso8601String(),
    'archivedAt': archivedAt?.toIso8601String(),
  };

  factory Announcement.fromJson(String id, Map<String, dynamic> json) {
    final audienceName = json['audience'] as String?;
    return Announcement(
      id: json['id'] as int? ?? id.hashCode,
      firebaseKey: id,
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      audience: AnnouncementAudience.values.firstWhere(
        (audience) => audience.name == audienceName,
        orElse: () => AnnouncementAudience.everyone,
      ),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      scheduledFor: DateTime.tryParse(json['scheduledFor'] as String? ?? ''),
      publishedAt: DateTime.tryParse(json['publishedAt'] as String? ?? ''),
      archivedAt: DateTime.tryParse(json['archivedAt'] as String? ?? ''),
    );
  }
}
