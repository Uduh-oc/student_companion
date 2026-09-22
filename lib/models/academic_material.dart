import 'package:googleapis/drive/v3.dart' as drive;
import 'material_category.dart';

/// Strongly-typed domain model for an academic material stored in Google Drive.
class AcademicMaterial {
  /// Unique Immutable Google Drive File ID (Primary Key)
  final String driveFileId;

  /// Display filename on Google Drive
  final String fileName;

  /// Associated Course Code (e.g. "CSC306")
  final String courseCode;

  /// Academic Level (e.g. "300")
  final String level;

  /// Academic Semester (e.g. "First" or "Second")
  final String semester;

  /// Material Category (Reading Material vs Past Question)
  final MaterialCategory category;

  /// File size in bytes
  final int sizeBytes;

  /// MIME content type (e.g. "application/pdf")
  final String mimeType;

  /// Upload timestamp
  final DateTime uploadDate;

  /// Last modification timestamp on Google Drive
  final DateTime lastModified;

  /// Direct web preview/view link from Google Drive
  final String? webViewLink;

  const AcademicMaterial({
    required this.driveFileId,
    required this.fileName,
    required this.courseCode,
    required this.level,
    required this.semester,
    required this.category,
    required this.sizeBytes,
    required this.mimeType,
    required this.uploadDate,
    required this.lastModified,
    this.webViewLink,
  });

  /// Formats the raw byte size into a human-readable string (e.g. "2.4 MB").
  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Factory constructor to map a raw Google Drive [drive.File] instance into an [AcademicMaterial].
  factory AcademicMaterial.fromDriveFile(
    drive.File file, {
    required String courseCode,
    required String level,
    required String semester,
    required MaterialCategory category,
  }) {
    return AcademicMaterial(
      driveFileId: file.id ?? '',
      fileName: file.name ?? 'Untitled Document',
      courseCode: courseCode,
      level: level,
      semester: semester,
      category: category,
      sizeBytes: int.tryParse(file.size ?? '0') ?? 0,
      mimeType: file.mimeType ?? 'application/octet-stream',
      uploadDate: file.createdTime ?? DateTime.now(),
      lastModified: file.modifiedTime ?? DateTime.now(),
      webViewLink: file.webViewLink,
    );
  }

  /// Convert object to JSON for local persistence (Pinned / Recent storage).
  Map<String, dynamic> toJson() {
    return {
      'driveFileId': driveFileId,
      'fileName': fileName,
      'courseCode': courseCode,
      'level': level,
      'semester': semester,
      'category': category.name,
      'sizeBytes': sizeBytes,
      'mimeType': mimeType,
      'uploadDate': uploadDate.toIso8601String(),
      'lastModified': lastModified.toIso8601String(),
      'webViewLink': webViewLink,
    };
  }

  /// Reconstruct object from local JSON storage.
  factory AcademicMaterial.fromJson(Map<String, dynamic> json) {
    return AcademicMaterial(
      driveFileId: json['driveFileId'] as String,
      fileName: json['fileName'] as String,
      courseCode: json['courseCode'] as String,
      level: json['level'] as String,
      semester: json['semester'] as String,
      category: MaterialCategory.values.firstWhere(
        (e) => e.name == json['category'],
        orElse: () => MaterialCategory.readingMaterial,
      ),
      sizeBytes: json['sizeBytes'] as int? ?? 0,
      mimeType: json['mimeType'] as String? ?? 'application/octet-stream',
      uploadDate: DateTime.parse(json['uploadDate'] as String),
      lastModified: DateTime.parse(json['lastModified'] as String),
      webViewLink: json['webViewLink'] as String?,
    );
  }
}