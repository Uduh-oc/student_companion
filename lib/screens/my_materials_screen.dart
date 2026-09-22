import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart'; // Make sure file_picker is in pubspec.yaml
import 'package:material_symbols_icons/symbols.dart';
import 'dart:io';

import 'package:student_companion/models/material_category.dart';
import '../screens/course_materials_screen.dart';
import '../services/material_service.dart'; // Adjust import path
import '../models/academic_material.dart';
import '../screens/material_viewer_screen.dart';

// --- Local Data Models ---
class PinnedItem {
  final String id;
  final String title;
  final bool isPastQuestion;

  const PinnedItem({
    required this.id,
    required this.title,
    this.isPastQuestion = false,
  });
}

class CourseFolderItem {
  final String id;
  final String courseCode;
  final int fileCount;

  const CourseFolderItem({
    required this.id,
    required this.courseCode,
    required this.fileCount,
  });
}

class MyMaterialsScreen extends StatefulWidget {
  final MaterialService? materialService;
  final VoidCallback? onBack;

  const MyMaterialsScreen({super.key, this.materialService, this.onBack});

  @override
  State<MyMaterialsScreen> createState() => _MyMaterialsScreenState();
}

class _MyMaterialsScreenState extends State<MyMaterialsScreen> {
  bool _isLoading = false;
  String _searchQuery = '';

  // Data Holders
  List<AcademicMaterial> _pinnedMaterials = [];
  List<CourseFolderItem> _courseFolders = [];
  bool _isLoadingPinned = true;

  @override
  void initState() {
    super.initState();
    _loadMaterialsData();
    _loadPinnedMaterials();
  }

  /// 🔄 Fetches live data from MaterialService (or falls back to initial setup)
  Future<void> _loadMaterialsData() async {
    if (widget.materialService == null) return;

    setState(() => _isLoading = true);

    try {
      // 1. Fetch course folders from Google Drive
      final driveFolders = await widget.materialService!.listAllCourseFolders();
      if (mounted) {
        setState(() {
          _courseFolders = driveFolders
              .map(
                (f) => CourseFolderItem(
                  id: f.courseCode,
                  courseCode: f.courseCode,
                  fileCount: f.totalFiles,
                ),
              )
              .toList();

          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error loading materials: $e')));
      }
    }
  }

  Future<void> _loadPinnedMaterials() async {
    setState(() {
      _isLoadingPinned = true;
    });

    try {
      final pinned = await widget.materialService?.getPinnedMaterials() ?? [];
      if (mounted) {
        setState(() {
          _pinnedMaterials = pinned;
          _isLoadingPinned = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingPinned = false;
        });
      }
    }
  }

  /// 📤 File Upload Handler
  void _showUploadBottomSheet(BuildContext context) async {
    // Brand Palette
    const backgroundColor = Color(0xFFEFEFEF);
    const sandContainerColor = Color(0xFFF5DBB9);
    const itemCardColor = Color(0xFFE6E8EC);
    const primaryTitleColor = Color(0xFFA46E3A);
    const textDark = Color(0xFF1C1C1C);
    const textMuted = Color(0xFF6E6E6E);

    if (widget.materialService == null) return;
    // 2. Fetch registered courses from Firestore before opening the sheet
    List<String> userCourses = [];
    try {
      userCourses = await widget.materialService!.fetchUserRegisteredCourses();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error loading course')));
      }
      return;
    }

    if (!context.mounted) return;

    if (userCourses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No registered courses found for this semester.'),
          backgroundColor: Color(0xFFB71C1C),
        ),
      );
      return;
    }

    PlatformFile? selectedFile;
    String? selectedCourse =
        userCourses.first; // Default or pick from registered courses
    MaterialCategory selectedCategory = MaterialCategory.readingMaterial;
    bool isUploading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Title & Close Button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Upload Study Material',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: textDark,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: textDark),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 1. File Picker Field
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      final result = await FilePicker.platform.pickFiles(
                        type: FileType.custom,
                        allowedExtensions: [
                          'pdf',
                          'doc',
                          'docx',
                          'ppt',
                          'pptx',
                          'png',
                          'jpg',
                        ],
                        withData: true,
                      );
                      if (result != null && result.files.isNotEmpty) {
                        setModalState(() => selectedFile = result.files.single);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: itemCardColor,
                        border: Border.all(
                          color: selectedFile != null
                              ? primaryTitleColor
                              : Colors.transparent,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.attach_file_rounded,
                            color: selectedFile != null
                                ? primaryTitleColor
                                : textMuted,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              selectedFile != null
                                  ? selectedFile!.name
                                  : 'Select Document (PDF, DOCX, Image...)',
                              style: TextStyle(
                                color: selectedFile != null
                                    ? textDark
                                    : textMuted,
                                fontWeight: selectedFile != null
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. Select Course Code Dropdown
                  DropdownButtonFormField<String>(
                    value: selectedCourse,
                    dropdownColor: backgroundColor,
                    style: const TextStyle(
                      color: textDark,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Course',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                      labelStyle: const TextStyle(color: textMuted),
                      filled: true,
                      fillColor: itemCardColor,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: primaryTitleColor,
                          width: 1.5,
                        ),
                      ),
                    ),
                    items: userCourses.map((course) {
                      return DropdownMenuItem(
                        value: course,
                        child: Text(
                          course,
                          style: const TextStyle(color: textDark),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null)
                        setModalState(() => selectedCourse = val);
                    },
                  ),
                  const SizedBox(height: 16),

                  // 3. Select Material Category Choice Chips
                  const Text(
                    'Category',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: textDark,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Reading Material',
                              style: TextStyle(
                                color:
                                    selectedCategory ==
                                        MaterialCategory.readingMaterial
                                    ? textDark
                                    : textMuted,
                                fontWeight:
                                    selectedCategory ==
                                        MaterialCategory.readingMaterial
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                          selected:
                              selectedCategory ==
                              MaterialCategory.readingMaterial,
                          selectedColor: sandContainerColor,
                          backgroundColor: itemCardColor,
                          showCheckmark: false,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color:
                                  selectedCategory ==
                                      MaterialCategory.readingMaterial
                                  ? primaryTitleColor
                                  : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          onSelected: (selected) {
                            if (selected)
                              setModalState(
                                () => selectedCategory =
                                    MaterialCategory.readingMaterial,
                              );
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Past Question',
                              style: TextStyle(
                                color:
                                    selectedCategory ==
                                        MaterialCategory.pastQuestion
                                    ? textDark
                                    : textMuted,
                                fontWeight:
                                    selectedCategory ==
                                        MaterialCategory.pastQuestion
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                          selected:
                              selectedCategory == MaterialCategory.pastQuestion,
                          selectedColor: sandContainerColor,
                          backgroundColor: itemCardColor,
                          showCheckmark: false,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color:
                                  selectedCategory ==
                                      MaterialCategory.pastQuestion
                                  ? primaryTitleColor
                                  : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          onSelected: (selected) {
                            if (selected)
                              setModalState(
                                () => selectedCategory =
                                    MaterialCategory.pastQuestion,
                              );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // 4. Submit Upload Button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryTitleColor,
                        disabledBackgroundColor: primaryTitleColor.withOpacity(
                          0.4,
                        ),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: (selectedFile == null || isUploading)
                          ? null
                          : () async {
                              setModalState(() => isUploading = true);

                              try {
                                if (kIsWeb) {
                                  await widget.materialService!
                                      .uploadCourseMaterial(
                                        fileBytes: selectedFile!.bytes,
                                        fileName: selectedFile!.name,
                                        courseCode: selectedCourse!,
                                        category: selectedCategory,
                                      );
                                } else {
                                  await widget.materialService!
                                      .uploadCourseMaterial(
                                        localFile: File(selectedFile!.path!),
                                        courseCode: selectedCourse!,
                                        category: selectedCategory,
                                      );
                                }

                                if (context.mounted) {
                                  Navigator.pop(context); // Close bottom sheet
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'File uploaded successfully!',
                                      ),
                                      backgroundColor: primaryTitleColor,
                                    ),
                                  );
                                  _loadMaterialsData(); // Refresh UI
                                }
                              } catch (e) {
                                setModalState(() => isUploading = false);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Upload failed: $e'),
                                      backgroundColor: const Color(0xFFB71C1C),
                                    ),
                                  );
                                }
                              }
                            },
                      child: isUploading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.5,
                              ),
                            )
                          : const Text(
                              'Upload to Drive',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildEmptyState() {
    const textMuted = Color(0xFF6E6E6E);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48.0, horizontal: 24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.folder_open_rounded, size: 64, color: textMuted),
            SizedBox(height: 16),
            Text(
              "No uploaded materials in drive yet",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const backgroundColor = Color(0xFFEFEFEF);
    const sandContainerColor = Color(0xFFF5DBB9);
    const itemCardColor = Color(0xFFE6E8EC);
    const primaryTitleColor = Color(0xFFA46E3A);
    const textDark = Color(0xFF1C1C1C);
    const textMuted = Color(0xFF6E6E6E);

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Stack(
          children: [
            RefreshIndicator(
              onRefresh: _loadMaterialsData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20.0,
                  vertical: 16.0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. TOP HEADER
                    Row(
                      children: [
                        InkWell(
                          onTap: () {
                            if (widget.onBack != null) {
                              widget.onBack!();
                            } else {
                              Navigator.maybePop(context);
                            }
                          },
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: sandContainerColor,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 20,
                              color: textDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        const Text(
                          'My Materials',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: primaryTitleColor,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // 2. SEARCH BAR + HISTORY
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 46,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              color: sandContainerColor,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.search,
                                  color: textDark,
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    onChanged: (value) {
                                      setState(() => _searchQuery = value);
                                    },
                                    decoration: const InputDecoration(
                                      hintText:
                                          'Search your uploaded materials',
                                      hintStyle: TextStyle(
                                        color: Color(0xFF70604F),
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      border: InputBorder.none,
                                      isDense: true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                    ),

                    const SizedBox(height: 24),
                    // 4. PINNED MATERIALS CARD
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: sandContainerColor,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: const [
                              Text(
                                'Pinned Materials',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: textDark,
                                ),
                              ),
                              Icon(
                                Symbols.pinboard_rounded,
                                fill: 1,
                                color: textDark,
                                size: 26,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // 🔄 LOADING STATE
                          if (_isLoadingPinned)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24.0),
                              child: Center(
                                child: CircularProgressIndicator(
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    primaryTitleColor,
                                  ),
                                ),
                              ),
                            )
                          // 📌 EMPTY STATE: Centered outlined pin icon with message
                          else if (_pinnedMaterials.isEmpty)
                            _buildEmptyPinnedState()
                          // 📄 LIVE PINNED ITEMS LIST
                          else
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _pinnedMaterials.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final item = _pinnedMaterials[index];
                                final isPastQuestion = item.category
                                    .toString()
                                    .toLowerCase()
                                    .contains('question');

                                return Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () {
                                      MaterialViewerScreen.launch(
                                        context,
                                        material: item,
                                        materialService: widget.materialService,
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 14,
                                      ),
                                      decoration: BoxDecoration(
                                        color: itemCardColor,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            isPastQuestion
                                                ? Icons.quiz_rounded
                                                : Icons.library_books_rounded,
                                            size: 28,
                                            color: textDark,
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Text(
                                              item.fileName,
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                                color: textDark,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // 5. UPLOADED MATERIALS GRID
                    const Text(
                      'Uploaded Materials',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: primaryTitleColor,
                      ),
                    ),
                    const SizedBox(height: 14),

                    _isLoading
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: primaryTitleColor,
                            ),
                          )
                        : _filteredFolders().isEmpty
                        ? _buildEmptyState()
                        : GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _filteredFolders().length,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                  childAspectRatio: 0.88,
                                ),
                            itemBuilder: (context, index) {
                              final folder = _filteredFolders()[index];
                              return InkWell(
                                onTap: () {
                                  //null guard
                                  if (widget.materialService == null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Service initializing... please try again in a moment.',
                                        ),
                                      ),
                                    );
                                    return;
                                  }
                                  // Open folder contents view
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          CourseMaterialsScreen(
                                            courseCode: folder.courseCode,
                                            materialService:
                                                widget.materialService!,
                                          ),
                                    ),
                                  );
                                },
                                borderRadius: BorderRadius.circular(20),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Container(
                                        width: double.infinity,
                                        decoration: BoxDecoration(
                                          color: sandContainerColor,
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: const Center(
                                          child: Icon(
                                            Icons.folder_rounded,
                                            size: 76,
                                            color: Color(0xFF232323),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      folder.courseCode,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: textDark,
                                      ),
                                    ),
                                    Text(
                                      '${folder.fileCount} files',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),

                    const SizedBox(height: 80),
                  ],
                ),
              ),
            ),

            // 6. UPLOAD FAB
            Positioned(
              right: 20,
              bottom: 20,
              child: InkWell(
                onTap: () => _showUploadBottomSheet(context),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5B070),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.create_new_folder_rounded,
                    color: textDark,
                    size: 28,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Helper to filter folders by search query
  List<CourseFolderItem> _filteredFolders() {
    if (_searchQuery.isEmpty) return _courseFolders;
    return _courseFolders
        .where(
          (f) =>
              f.courseCode.toLowerCase().contains(_searchQuery.toLowerCase()),
        )
        .toList();
  }

  Widget _buildEmptyPinnedState() {
    const textDark = Color(0xFF1C1C1C);
    const textMuted = Color(0xFF6E6E6E);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48.0, horizontal: 24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Color(0xFFE8E2D9), // Light warm sand container
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.push_pin_outlined,
                size: 40,
                color: Color(0xFF8C7A6B), // Muted brown/sand icon
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No pinned items yet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Pin important materials from your course pages for quick access here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
