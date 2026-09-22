/// Represents the allowed academic material categories in Google Drive.
enum MaterialCategory {
  readingMaterial,
  pastQuestion;

  /// Returns the exact subfolder name used inside Google Drive.
  String get folderName {
    switch (this) {
      case MaterialCategory.readingMaterial:
        return 'readingMaterials';
      case MaterialCategory.pastQuestion:
        return 'pastQuestions';
    }
  }

  /// Returns a user-friendly display string.
  String get displayName {
    switch (this) {
      case MaterialCategory.readingMaterial:
        return 'Reading Material';
      case MaterialCategory.pastQuestion:
        return 'Past Question';
    }
  }

  /// Helper factory to convert Google Drive folder names back into an enum.
  static MaterialCategory fromFolderName(String name) {
    if (name.toLowerCase() == 'pastquestions') {
      return MaterialCategory.pastQuestion;
    }
    return MaterialCategory.readingMaterial;
  }
}