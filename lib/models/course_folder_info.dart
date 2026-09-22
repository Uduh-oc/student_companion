/// Represents a course folder inside StudentCompanionMyNotes with file count metadata.
class CourseFolderInfo {
  final String courseCode;
  final String level;
  final String semester;
  final int totalFiles;

  const CourseFolderInfo({
    required this.courseCode,
    required this.level,
    required this.semester,
    required this.totalFiles,
  });
}