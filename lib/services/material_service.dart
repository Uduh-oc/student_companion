import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/academic_material.dart';
import '../models/course_folder_info.dart';
import '../models/material_category.dart';
import '../models/material_resource.dart';

/// Exception thrown when file uploads violate system limits or constraints.
class MaterialUploadException implements Exception {
  final String message;
  const MaterialUploadException(this.message);

  @override
  String toString() => message;
}

/// Helper to attach Google OAuth headers to HTTP requests
class GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _client.send(request);
  }
}

/// Service responsible for managing all student academic materials inside Google Drive.
/// Google Drive acts as the single source of truth.
class MaterialService {
  static const String _rootFolderName = 'StudentCompanionMyNotes';
  static const int _maxSizeBytes = 50 * 1024 * 1024; // 50 MB limit
  static const String _pinnedKey = 'sc_pinned_materials_v1';
  static const String _recentKey = 'sc_recent_materials_v1';
  static const int cacheWarningThresholdBytes = 1024 * 1024 * 1024;

  final Future<http.Client> Function() _authenticatedClientProvider;
  
  /// Constructor accepting a provider function that yields an authenticated HTTP client
  /// (e.g. from GoogleSignIn().authenticatedClient()).
  MaterialService({
    required Future<http.Client> Function() authenticatedClientProvider,
  }) : _authenticatedClientProvider = authenticatedClientProvider;

  /// Helper to acquire a fresh instance of the Google Drive API.
  Future<drive.DriveApi> _getDriveApi() async {
    final client = await _authenticatedClientProvider();
    return drive.DriveApi(client);
  }

  // Helper method to get the base cache directory
  Future<Directory?> _getCacheBaseDir() async {
    if(kIsWeb) return null;
    final docsDir = await getApplicationDocumentsDirectory();
    return Directory('${docsDir.path}/materials');
  }

  // Helper method to resolve local file path for a material
  Future<String?> _resolveLocalFilePath(AcademicMaterial material, String courseCode) async {
    if (kIsWeb) return null;
    final baseDir = await _getCacheBaseDir();
    if (baseDir == null) return null;
    
    // Sanitize file name and include driveFileId to guarantee uniqueness
    final safeFileName = material.fileName.replaceAll(RegExp(r'[^\w\.-]'), '_');
    final uniqueName = '${material.driveFileId}_$safeFileName';
    
    return '${baseDir.path}/$courseCode/$uniqueName';
  }

  // ---------------------------------------------------------------------------
  // MAIN WORKFLOW: OPEN MATERIAL
  // ---------------------------------------------------------------------------

  /// Prepares a material for viewing.
  /// On Web: Returns a Google Drive preview URL.
  /// On Mobile/Desktop: Downloads (if needed) and returns a local file path.

  /// Upgraded openMaterial method in MaterialService
  Future<MaterialResource> openMaterial(
    AcademicMaterial material, {
    String? courseCode,
    void Function(int downloadedBytes, int totalBytes)? onProgress,
  }) async {
    // 1. WEB PLATFORM HANDLING
    if (kIsWeb) {
      await recordRecentMaterial(material);
      final webUrl = 'https://drive.google.com/file/d/${material.driveFileId}/view';
      return MaterialResource(
        pathOrUrl: webUrl,
        type: ResourceType.webUrl,
        mimeType: material.mimeType,
        fileName: material.fileName,
      );
    }

    // 2. RESOLVE COURSE & STRUCTURED DIRECTORY (materials/{courseCode}/)
    final effectiveCourseCode = (courseCode != null && courseCode.isNotEmpty)
        ? courseCode
        : (material.courseCode);

    final baseDir = await _getCacheBaseDir();
    final courseFolder = Directory('${baseDir!.path}/$effectiveCourseCode');
    
    if (!await courseFolder.exists()) {
      await courseFolder.create(recursive: true);
    }

    // Standardized cached file path using unique Drive File ID
    final safeFileName = material.fileName.replaceAll(RegExp(r'[^\w\.-]'), '_');
    final localPath = '${courseFolder.path}/${material.driveFileId}_$safeFileName';
    final localFile = File(localPath);

    // 3. DOWNLOAD VIA EXISTING _getDriveApi() IF NOT CACHED
    if (!await localFile.exists()) {
      final driveApi = await _getDriveApi();
      final drive.Media media = await driveApi.files.get(
        material.driveFileId,
        downloadOptions: drive.DownloadOptions.fullMedia,
      ) as drive.Media;

      final totalBytes = media.length ?? 0;
      int downloadedBytes = 0;
      final sink = localFile.openWrite();

      await for (final chunk in media.stream) {
        sink.add(chunk);
        downloadedBytes += chunk.length;
        if (onProgress != null) {
          onProgress(downloadedBytes, totalBytes);
        }
      }
      await sink.flush();
      await sink.close();
    }

    // 4. REGISTER IN RECENTLY OPENED LIST
    await recordRecentMaterial(material);

    // 5. RETURN UNIFIED RESOURCE
    return MaterialResource(
      pathOrUrl: localFile.path,
      type: ResourceType.localFile,
      mimeType: material.mimeType,
      fileName: material.fileName,
      fileSize: await localFile.length(),
    );
  }

  // ---------------------------------------------------------------------------
  // CACHE UTILITY OPERATIONS
  // ---------------------------------------------------------------------------

  /// Checks whether a material is cached locally.
  Future<bool> isMaterialCached(AcademicMaterial material, String courseCode) async {
    if (kIsWeb) return false;
    final path = await _resolveLocalFilePath(material, courseCode);
    if (path == null) return false;
    return await File(path).exists();
  }

  /// Returns the cached file path if it exists.
  Future<String?> getCachedMaterialPath(AcademicMaterial material, String courseCode) async {
    if (kIsWeb) return null;
    final path = await _resolveLocalFilePath(material, courseCode);
    if (path != null && await File(path).exists()) {
      return path;
    }
    return null;
  }

  /// Force-refreshes a cached material by deleting the local file and downloading fresh
  Future<MaterialResource> refreshCachedMaterial(
    AcademicMaterial material, {
    String? courseCode,
    void Function(int downloadedBytes, int totalBytes)? onProgress,
  }) async {
    if (!kIsWeb) {
      final baseDir = await _getCacheBaseDir();
      final code = courseCode ?? material.courseCode;
      final safeFileName = material.fileName.replaceAll(RegExp(r'[^\w\.-]'), '_');
      final file = File('${baseDir!.path}/$code/${material.driveFileId}_$safeFileName');
      
      if (await file.exists()) {
        await file.delete();
      }
    }

    return openMaterial(
      material,
      courseCode: courseCode,
      onProgress: onProgress,
    );
  }

  /// Deletes a specific cached material.
  Future<void> deleteCachedMaterial(AcademicMaterial material, String courseCode) async {
    if (kIsWeb) return;
    final path = await _resolveLocalFilePath(material, courseCode);
    if (path != null) {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  /// Clears all cached materials for a specific course code.
  Future<void> clearCourseCache(String courseCode) async {
    if (kIsWeb) return;
    final baseDir = await _getCacheBaseDir();
    if (baseDir == null) return;

    final courseDir = Directory('${baseDir.path}/$courseCode');
    if (await courseDir.exists()) {
      await courseDir.delete(recursive: true);
    }
  }

  /// Clears all cached materials across all courses.
  Future<void> clearAllCache() async {
    if (kIsWeb) return;
    final baseDir = await _getCacheBaseDir();
    if (baseDir != null && await baseDir.exists()) {
      await baseDir.delete(recursive: true);
    }
  }

  // ---------------------------------------------------------------------------
  // CACHE MONITORING & STORAGE STATS
  // ---------------------------------------------------------------------------

  /// Returns total cache size in bytes.
  Future<int> getCacheSizeInBytes() async {
    if (kIsWeb) return 0;
    final baseDir = await _getCacheBaseDir();
    if (baseDir == null || !await baseDir.exists()) return 0;

    int totalBytes = 0;
    await for (final FileSystemEntity entity in baseDir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        totalBytes += await entity.length();
      }
    }
    return totalBytes;
  }

  /// Checks if total cache usage exceeds the warning threshold (1 GB).
  Future<bool> isCacheThresholdExceeded({int threshold = cacheWarningThresholdBytes}) async {
    final currentUsage = await getCacheSizeInBytes();
    return currentUsage >= threshold;
  }

  // ==========================================================================
  // UPLOAD MATERIAL
  // ==========================================================================

  /// Uploads a local file to the student's Google Drive inside the structured path:
  /// `StudentCompanionMyNotes/{level}/{semester}/{courseCode}/{category}/`
  ///
  /// - Validates file size (max 50MB).
  /// - Verifies course code registration.
  /// - Automatically creates missing parent folders lazily.
  Future<AcademicMaterial> uploadMaterial({
    File? localFile,
    List<int>? fileBytes,
    String? fileName,
    required String courseCode,
    required String level,
    required String semester,
    required MaterialCategory category,
    required List<String> registeredCourses,
  }) async {
    // 1. Course registration check
    final normalizedCourse = courseCode.trim().toUpperCase();
    final isRegistered = registeredCourses.any((c) => c.trim().toUpperCase() == normalizedCourse);
    if (!isRegistered) {
      throw const MaterialUploadException("You are not registered for this course.");
    }

    // 2. Resolve stream, size, and file name safely for both Web and Mobile
    Stream<List<int>> mediaStream;
    int fileSizeBytes;
    String driveFilename;

    if (fileBytes != null) {
      // Web execution using raw bytes
      mediaStream = Stream.value(fileBytes);
      fileSizeBytes = fileBytes.length;
      driveFilename = fileName ?? 'uploaded_document';
    } else if (localFile != null) {
      // Mobile/Desktop execution using File
      mediaStream = localFile.openRead();
      fileSizeBytes = await localFile.length();
      driveFilename = fileName ?? localFile.path.split('/').last.split('\\').last;
    } else {
      throw Exception('No file or byte data provided for upload.');
    }

    // 3. File size validation (10MB limit)
    if (fileSizeBytes > _maxSizeBytes) {
      throw const MaterialUploadException("File size exceeds the 10 MB limit.");
    }

    final driveApi = await _getDriveApi();

    // 4. Lazy Folder Creation: Ensure full folder path exists
    final targetFolderId = await _resolveLazyFolderPath(
      driveApi: driveApi,
      level: level,
      semester: semester,
      courseCode: normalizedCourse,
      category: category,
    );

    // 5. Construct Drive file metadata
    final driveFileToUpload = drive.File()
      ..name = driveFilename
      ..parents = [targetFolderId];

    // 6. Stream file media to Google Drive
    final media = drive.Media(mediaStream, fileSizeBytes);
    final uploadedFile = await driveApi.files.create(
      driveFileToUpload,
      uploadMedia: media,
      $fields: 'id, name, mimeType, size, createdTime, modifiedTime, webViewLink',
    );

    return AcademicMaterial.fromDriveFile(
      uploadedFile,
      courseCode: normalizedCourse,
      level: level,
      semester: semester,
      category: category,
    );
  }

  // ==========================================================================
  // LIST COURSE MATERIALS
  // ==========================================================================

  /// Retrieves all uploaded materials for a specific [courseCode] and [category].
  Future<List<AcademicMaterial>> listCourseMaterials({
    required String courseCode,
    required String level,
    required String semester,
    required MaterialCategory category,
  }) async {
    final driveApi = await _getDriveApi();
    final normalizedCourse = courseCode.trim().toUpperCase();

    // Find category folder ID without creating missing folders
    final categoryFolderId = await _findFolderPath(
      driveApi: driveApi,
      level: level,
      semester: semester,
      courseCode: normalizedCourse,
      category: category,
    );

    if (categoryFolderId == null) {
      return []; // Folder doesn't exist yet, return empty list
    }

    final query = "'$categoryFolderId' in parents and mimeType != 'application/vnd.google-apps.folder' and trashed = false";
    final fileList = await driveApi.files.list(
      q: query,
      $fields: 'files(id, name, mimeType, size, createdTime, modifiedTime, webViewLink)',
    );

    final files = fileList.files ?? [];
    return files
        .map((f) => AcademicMaterial.fromDriveFile(
              f,
              courseCode: normalizedCourse,
              level: level,
              semester: semester,
              category: category,
            ))
        .toList();
  }

  Future<List<AcademicMaterial>> fetchAllCoursematerials(String courseCode) async {
    // 1. Derive level and semester automatically using your helper
    final (level, semester) = parseCourseDetails(courseCode);

    // 2. Query both category subfolders using your existing listCourseMaterials method
    final readingMaterial= await listCourseMaterials(
      courseCode: courseCode,
      level: level,
      semester: semester,
      category: MaterialCategory.readingMaterial,
    );

    final pastQuestion = await listCourseMaterials(
      courseCode: courseCode,
      level: level,
      semester: semester,
      category: MaterialCategory.pastQuestion,
    );

    return[...readingMaterial, ...pastQuestion];
  }

  // ==========================================================================
  // LIST ALL COURSE FOLDERS
  // ==========================================================================

  /// Returns all available course folders within `StudentCompanionMyNotes/`,
  /// including empty course folders, for UI rendering in the My Materials screen.
  Future<List<CourseFolderInfo>> listAllCourseFolders() async {
    final driveApi = await _getDriveApi();
    final rootId = await _findFolderByName(driveApi, _rootFolderName, 'root');
    if (rootId == null) return [];

    final List<CourseFolderInfo> courseFolders = [];

    // Level folders
    final levelFolders = await _listSubFolders(driveApi, rootId);
    for (final levelFolder in levelFolders) {
      final levelName = levelFolder.name ?? '';

      // Semester folders
      final semesterFolders = await _listSubFolders(driveApi, levelFolder.id!);
      for (final semFolder in semesterFolders) {
        final semesterName = semFolder.name ?? '';

        // Course folders
        final courses = await _listSubFolders(driveApi, semFolder.id!);
        for (final courseFolder in courses) {
          final courseCode = courseFolder.name ?? '';

          // Count materials across both category subfolders
          int fileCount = 0;
          final categories = await _listSubFolders(driveApi, courseFolder.id!);
          for (final catFolder in categories) {
            final catFiles = await driveApi.files.list(
              q: "'${catFolder.id}' in parents and mimeType != 'application/vnd.google-apps.folder' and trashed = false",
              $fields: 'files(id)',
            );
            fileCount += (catFiles.files ?? []).length;
          }

          courseFolders.add(CourseFolderInfo(
            courseCode: courseCode,
            level: levelName,
            semester: semesterName,
            totalFiles: fileCount,
          ));
        }
      }
    }

    return courseFolders;
  }

  // ==========================================================================
  // SEARCH MATERIALS
  // ==========================================================================

  /// Searches materials matching [query] against filenames across all course folders.
  Future<List<AcademicMaterial>> searchMaterials(String query) async {
    final cleanQuery = query.trim().replaceAll("'", "\\'");
    if (cleanQuery.isEmpty) return [];

    final driveApi = await _getDriveApi();
    final searchQuery = "name contains '$cleanQuery' and mimeType != 'application/vnd.google-apps.folder' and trashed = false";

    final response = await driveApi.files.list(
      q: searchQuery,
      $fields: 'files(id, name, mimeType, size, createdTime, modifiedTime, webViewLink, parents)',
    );

    final files = response.files ?? [];
    final List<AcademicMaterial> results = [];

    for (final f in files) {
      // Basic contextual fallback for global searches
      results.add(AcademicMaterial.fromDriveFile(
        f,
        courseCode: 'Search Result',
        level: 'N/A',
        semester: 'N/A',
        category: MaterialCategory.readingMaterial,
      ));
    }

    return results;
  }

  // ==========================================================================
  // RENAME & DELETE OPERATIONS
  // ==========================================================================

  /// Renames the actual file on Google Drive. Google Drive remains the source of truth.

  /// Renames a file on Google Drive using its file ID
  Future<void> renameMaterialById({
    required String fileId,
    required String newFileName,
  }) async {
    final driveApi = await _getDriveApi();
    final driveFileToUpdate = drive.File()..name = newFileName;

    await driveApi.files.update(
      driveFileToUpdate,
      fileId,
    );
  }

  Future<AcademicMaterial> renameMaterial(AcademicMaterial material, String newFileName) async {
    final driveApi = await _getDriveApi();
    final driveFileToUpdate = drive.File()..name = newFileName;

    final updated = await driveApi.files.update(
      driveFileToUpdate,  
      material.driveFileId,
      $fields: 'id, name, mimeType, size, createdTime, modifiedTime, webViewLink',
    );

    return AcademicMaterial.fromDriveFile(
      updated,
      courseCode: material.courseCode,
      level: material.level,
      semester: material.semester,
      category: material.category,
    );
  }

  /// Deletes the specified file from Google Drive.
  /// Empty parent folders are intentionally preserved.
  Future<void> deleteMaterial(String driveFileId) async {
    final driveApi = await _getDriveApi();
    await driveApi.files.delete(driveFileId);

    // Clean up local pin/recent references if present
    await unpinMaterial(driveFileId);
  }

  /// Pin/Unpin a file by updating its Google Drive 'starred' field
  Future<void> togglePinMaterial(String fileId, bool isPinned) async {
    final driveApi = await _getDriveApi();
    final fileUpdate = drive.File()..starred = isPinned;
    await driveApi.files.update(fileUpdate, fileId);
  }

  // ==========================================================================
  // PINNED MATERIALS (LOCAL PERSISTENCE)
  // ==========================================================================

  Future<void> pinMaterial(AcademicMaterial material) async {
    final prefs = await SharedPreferences.getInstance();
    final pinned = await getPinnedMaterials();

    if (!pinned.any((m) => m.driveFileId == material.driveFileId)) {
      pinned.add(material);
      final jsonList = pinned.map((m) => jsonEncode(m.toJson())).toList();
      await prefs.setStringList(_pinnedKey, jsonList);
    }
  }

  Future<void> unpinMaterial(String driveFileId) async {
    final prefs = await SharedPreferences.getInstance();
    final pinned = await getPinnedMaterials();

    pinned.removeWhere((m) => m.driveFileId == driveFileId);
    final jsonList = pinned.map((m) => jsonEncode(m.toJson())).toList();
    await prefs.setStringList(_pinnedKey, jsonList);
  }

  Future<List<AcademicMaterial>> getPinnedMaterials() async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getStringList(_pinnedKey) ?? [];
    return rawList.map((str) => AcademicMaterial.fromJson(jsonDecode(str))).toList();
  }

  // ==========================================================================
  // RECENT MATERIALS (LOCAL PERSISTENCE)
  // ==========================================================================

  Future<void> recordRecentMaterial(AcademicMaterial material) async {
    final prefs = await SharedPreferences.getInstance();
    final recents = await getRecentMaterials();

    // Remove duplicates and keep latest at top
    recents.removeWhere((m) => m.driveFileId == material.driveFileId);
    recents.insert(0, material);

    // Keep top 10 recent items
    if (recents.length > 10) {
      recents.removeRange(10, recents.length);
    }

    final jsonList = recents.map((m) => jsonEncode(m.toJson())).toList();
    await prefs.setStringList(_recentKey, jsonList);
  }

  Future<List<AcademicMaterial>> getRecentMaterials() async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getStringList(_recentKey) ?? [];
    return rawList.map((str) => AcademicMaterial.fromJson(jsonDecode(str))).toList();
  }

  // ==========================================================================
  // GOOGLE DRIVE HELPER METHODS
  // ==========================================================================

  /// Lazily resolves and creates each missing folder segment in the path hierarchy:
  /// `StudentCompanionMyNotes -> level -> semester -> courseCode -> category`
  Future<String> _resolveLazyFolderPath({
    required drive.DriveApi driveApi,
    required String level,
    required String semester,
    required String courseCode,
    required MaterialCategory category,
  }) async {
    final rootId = await _getOrCreateFolder(driveApi, _rootFolderName, 'root');
    final levelId = await _getOrCreateFolder(driveApi, level, rootId);
    final semesterId = await _getOrCreateFolder(driveApi, semester, levelId);
    final courseId = await _getOrCreateFolder(driveApi, courseCode, semesterId);
    final categoryId = await _getOrCreateFolder(driveApi, category.folderName, courseId);
    return categoryId;
  }

  /// Traverses path hierarchy to find target category folder ID without creating missing folders.
  Future<String?> _findFolderPath({
    required drive.DriveApi driveApi,
    required String level,
    required String semester,
    required String courseCode,
    required MaterialCategory category,
  }) async {
    final rootId = await _findFolderByName(driveApi, _rootFolderName, 'root');
    if (rootId == null) return null;

    final levelId = await _findFolderByName(driveApi, level, rootId);
    if (levelId == null) return null;

    final semesterId = await _findFolderByName(driveApi, semester, levelId);
    if (semesterId == null) return null;

    final courseId = await _findFolderByName(driveApi, courseCode, semesterId);
    if (courseId == null) return null;

    return await _findFolderByName(driveApi, category.folderName, courseId);
  }

  /// Queries Google Drive for an existing folder, or creates it if missing.
  Future<String> _getOrCreateFolder(drive.DriveApi driveApi, String name, String parentId) async {
    final existingId = await _findFolderByName(driveApi, name, parentId);
    if (existingId != null) return existingId;

    final folderMetadata = drive.File()
      ..name = name
      ..mimeType = 'application/vnd.google-apps.folder'
      ..parents = [parentId];

    final createdFolder = await driveApi.files.create(folderMetadata, $fields: 'id');
    return createdFolder.id!;
  }

  /// Finds a specific folder ID by name under a given parent ID.
  Future<String?> _findFolderByName(drive.DriveApi driveApi, String name, String parentId) async {
    final cleanName = name.replaceAll("'", "\\'");
    final query = "mimeType = 'application/vnd.google-apps.folder' and name = '$cleanName' and '$parentId' in parents and trashed = false";
    
    final result = await driveApi.files.list(q: query, $fields: 'files(id)');
    final files = result.files ?? [];
    return files.isNotEmpty ? files.first.id : null;
  }

  /// Lists all subfolders under a given parent folder ID.
  Future<List<drive.File>> _listSubFolders(drive.DriveApi driveApi, String parentId) async {
    final query = "mimeType = 'application/vnd.google-apps.folder' and '$parentId' in parents and trashed = false";
    final result = await driveApi.files.list(q: query, $fields: 'files(id, name)');
    return result.files ?? [];
  }

  // ==========================================================================
  // FIRESTORE & COURSE HELPERS
  // ==========================================================================

  /// Fetches registered course codes for the currently logged-in user 
  /// based on the active academic calendar session in Firestore.
  Future<List<String>> fetchUserRegisteredCourses() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('User is not authenticated.');
    }

    // 1. Get active session & semester metadata
    final metadataDoc = await FirebaseFirestore.instance
        .collection('academicCalendar')
        .doc('metadata')
        .get();

    if (!metadataDoc.exists || metadataDoc.data() == null) {
      throw Exception('Academic calendar metadata not found.');
    }

    final String activeSession = metadataDoc['activeSession'];
    final String activeSemester = metadataDoc['activeSemester'];

    // 2. Fetch registered courses document for active semester
    final docSnapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('registeredCourses')
        .doc('${activeSession}_$activeSemester')
        .get();

    if (!docSnapshot.exists || docSnapshot.data() == null) {
      return [];
    }

    final data = docSnapshot.data()!;
    final List<dynamic> rawCourses = data['courses'] ?? [];

    return rawCourses
        .map((c) {
          if (c is Map) {
            return (c['courseCode'] ?? c['courseId'] ?? '').toString();
          }
          return c.toString();
        })
        .where((code) => code.isNotEmpty)
        .toList();
  }

  /// Parses course level (e.g. '100', '300') and semester ('1st', '2nd') from a course code string.
  (String level, String semester) parseCourseDetails(String courseCode) {
    final digitsMatch = RegExp(r'\d+').firstMatch(courseCode);
    if (digitsMatch == null) return ('100', '1st');

    final courseNum = int.tryParse(digitsMatch.group(0)!) ?? 100;
    final levelNum = (courseNum ~/ 100) * 100;
    final level = '${levelNum > 0 ? levelNum : 100}';
    final semester = (courseNum % 2 != 0) ? '1st' : '2nd';

    return (level, semester);
  }

  /// High-level upload method that automatically handles level/semester derivation 
  /// and course registration validation internally.
  Future<AcademicMaterial> uploadCourseMaterial({
    File? localFile,
    List<int>? fileBytes,
    String? fileName,
    required String courseCode,
    required MaterialCategory category,
  }) async {
    final registeredCourses = await fetchUserRegisteredCourses();
    final (level, semester) = parseCourseDetails(courseCode);

    return uploadMaterial(
      localFile: localFile,
      fileBytes: fileBytes,
      fileName: fileName,
      courseCode: courseCode,
      level: level,
      semester: semester,
      category: category,
      registeredCourses: registeredCourses,
    );
  }
}