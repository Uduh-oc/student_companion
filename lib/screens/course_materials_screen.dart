import 'package:flutter/material.dart';
import 'package:student_companion/models/academic_material.dart';
import 'package:student_companion/models/material_category.dart';
import 'package:student_companion/services/material_service.dart';
import '../screens/material_viewer_screen.dart';


/// Enum for Tab / Material Categories
enum MaterialCategoryType { readingMaterial, pastQuestion }

/// Model for Course Material Presentation State
class CourseMaterialItem {
  final String id;
  final String title;
  final String subtitle;
  final MaterialCategoryType category;
  final bool isPinned;

  const CourseMaterialItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    this.isPinned = false,
  });
}

class CourseMaterialsScreen extends StatefulWidget {
  final String courseCode;
  final MaterialService materialService;

  const CourseMaterialsScreen({
    super.key,
    required this.courseCode,
    required this.materialService,
  });

  @override
  State<CourseMaterialsScreen> createState() => _CourseMaterialsScreenState();
}

class _CourseMaterialsScreenState extends State<CourseMaterialsScreen> {
  // Brand Palette Constants
  static const backgroundColor = Color(0xFFEFEFEF);
  static const sandContainerColor = Color(0xFFF5DBB9);
  static const primaryTitleColor = Color(0xFFA46E3A);
  static const textDark = Color(0xFF1C1C1C);
  static const textMuted = Color(0xFF6E6E6E);

  // ignore: unused_field
  bool _isLoading = true;
  String? _errorMessage;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  MaterialCategoryType _selectedCategory = MaterialCategoryType.readingMaterial;

  // Initial Data State (Prepared for future Service/Provider consumption)
  List<AcademicMaterial> _rawMaterials = [];
  List<CourseMaterialItem> _allMaterials = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadCourseMaterials();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ==========================================================================
  // 🔄 LIVE DATA FETCHING
  // ==========================================================================
  //date formatting 
    String _formatDateShort(DateTime? date) {
    if (date == null) return 'Unknown date';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }
  Future<void> _loadCourseMaterials() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final liveMaterials = await widget.materialService.fetchAllCoursematerials(widget.courseCode);
      final pinnedMaterials = await widget.materialService.getPinnedMaterials();

      if (mounted) {
        setState(() {
          _rawMaterials = liveMaterials;

          _allMaterials = liveMaterials.map((mat) {
            final isPinned = pinnedMaterials.any((p) => p.driveFileId == mat.driveFileId);
            return CourseMaterialItem(
              id: mat.driveFileId,
              title: mat.fileName,
              subtitle: '${mat.formattedSize} Uploaded ${_formatDateShort(mat.uploadDate)}',
              category: mat.category == MaterialCategory.pastQuestion
                  ? MaterialCategoryType.pastQuestion
                  : MaterialCategoryType.readingMaterial,
              isPinned: isPinned
            );
          }).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if(mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error Fetching materials: $e')),
        );
        //print(e);
      }
    }
  }

  // Filtered list based on active tab or course-wide search query
  List<CourseMaterialItem> get _displayedMaterials {
    List<CourseMaterialItem> list;

    if (_searchQuery.isNotEmpty) {
      // Course-wide search across both reading Materials and Past Questions
      list = _allMaterials.where((item) {
        final matchesTitle = item.title.toLowerCase().contains(_searchQuery.toLowerCase());
        final matchesSubtitle = item.subtitle.toLowerCase().contains(_searchQuery.toLowerCase());
        return matchesTitle || matchesSubtitle;
      }).toList();
    } else {
      // Scoped tab filtering
      list = _allMaterials.where((item) => item.category == _selectedCategory).toList();
    }

    // 📌 Sort: Pinned items float to the top
    list.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return 0; // Maintain original creation order for items in the same pinned state
    });

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isSearching = _searchQuery.isNotEmpty;
    final materialsToDisplay = _displayedMaterials;

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. APP BAR HEADER
                    Row(
                      children: [
                        InkWell(
                          onTap: () => Navigator.maybePop(context),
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
                        Text(
                          widget.courseCode,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: primaryTitleColor,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // 2. SEARCH BAR
                    Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: sandContainerColor,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.search, color: textDark, size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              onChanged: (val) {
                                setState(() {
                                  _searchQuery = val.trim();
                                });
                              },
                              decoration: InputDecoration(
                                hintText: 'Search inside of ${widget.courseCode}',
                                hintStyle: const TextStyle(
                                  color: Color(0xFF70604F),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                            ),
                          ),
                          if (isSearching)
                            IconButton(
                              icon: const Icon(Icons.close, size: 20, color: textDark),
                              onPressed: () {
                                _searchController.clear();
                                setState(() {
                                  _searchQuery = '';
                                });
                              },
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // 3. SEGMENTED PILL TOGGLE (Disappears when search is active)
                    if (!isSearching) ...[
                      Center(
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildSegmentPill('Reading materials', MaterialCategoryType.readingMaterial),
                              _buildSegmentPill('Past questions', MaterialCategoryType.pastQuestion),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // 4. DYNAMIC STATE HANDLING: LOADING -> ERROR -> EMPTY -> LIST
                  if (_isLoading)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40.0),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            CircularProgressIndicator(
                              valueColor: AlwaysStoppedAnimation<Color>(primaryTitleColor),
                            ),
                            SizedBox(height: 16),
                            Text(
                              'Fetching course materials...',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (_errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40.0),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 44,
                              color: Color(0xFFB71C1C),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _errorMessage!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: textDark,
                              ),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: _loadCourseMaterials,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryTitleColor,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: const Text(
                                'Retry',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (materialsToDisplay.isEmpty)
                    _buildEmptyState(isSearching)
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: materialsToDisplay.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final item = materialsToDisplay[index];
                        final borderRadius = _calculateGroupedBorderRadius(
                          index: index,
                          totalCount: materialsToDisplay.length,
                        );

                        return Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: borderRadius,
                            onTap: () {
                              final academicMaterial = AcademicMaterial(
                                driveFileId: item.id,
                                fileName: item.title,
                                courseCode: widget.courseCode,
                                level: '', // Safe fallback
                                semester: '', // Safe fallback
                                category: MaterialCategory.fromFolderName(item.category.name), // Or match item.category if enum mapping is available
                                sizeBytes: 0,
                                mimeType: 'application/pdf',
                                uploadDate: DateTime.now(),
                                lastModified: DateTime.now(),
                              );

                              MaterialViewerScreen.launch(
                                context,
                                material: academicMaterial,
                                materialService: widget.materialService,
                                courseCode: widget.courseCode,
                              );
                            },
                            onLongPress: () => _showContextMenu(context, item),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                              decoration: BoxDecoration(
                                color: sandContainerColor,
                                borderRadius: borderRadius,
                              ),
                              child : Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.title,
                                          style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w800,
                                            color: textDark,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          item.subtitle,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  if(item.isPinned) ...[
                                    const SizedBox(width: 12,),
                                    const Icon(
                                      Icons.push_pin_rounded,
                                      size: 20,
                                      color: textDark,
                                    )
                                  ]
                                ],
                              )
                              
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

  /// Segmented Pill Button Builder
  Widget _buildSegmentPill(String label, MaterialCategoryType category) {
    final isSelected = _selectedCategory == category;

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedCategory = category;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? sandContainerColor : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: textDark,
          ),
        ),
      ),
    );
  }

  /// Dynamic Corner Radius Calculator for Grouped Settings / List Styling
  BorderRadius _calculateGroupedBorderRadius({required int index, required int totalCount}) {
    const double radius = 20.0;

    if (totalCount == 1) {
      return BorderRadius.circular(radius);
    }
    if (index == 0) {
      return const BorderRadius.vertical(top: Radius.circular(radius));
    }
    if (index == totalCount - 1) {
      return const BorderRadius.vertical(bottom: Radius.circular(radius));
    }
    return BorderRadius.zero;
  }

  /// Contextual Menu Bottom Sheet (Long Press)
  void _showContextMenu(BuildContext context, CourseMaterialItem item) {
    showModalBottomSheet(
      context: context,
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle Bar
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFC4C4C4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: textDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 16),

                //Dynamic Pin / Unpin
                ListTile(
                  leading: Icon(
                    item.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                    color: primaryTitleColor,
                  ),
                  title: Text(
                    item.isPinned ? 'Unpin Material' : 'Pin Material',
                    style: const TextStyle(fontWeight: FontWeight.w600, color: textDark),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _handlePinToggle(item);
                  },
                ),

                //Rename option
                ListTile(
                  leading: const Icon(Icons.edit_outlined, color: primaryTitleColor),
                  title: const Text('Rename Material', style: TextStyle(fontWeight: FontWeight.w600, color: textDark)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _handleRename(item);
                  },
                ),

                //Delete material
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFB71C1C)),
                  title: const Text(
                    'Delete Material',
                    style: TextStyle(color: Color(0xFFB71C1C), fontWeight: FontWeight.w600),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _handleDelete(item);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Empty State Placeholder
  Widget _buildEmptyState(bool isSearching) {
    String message = '';
    IconData iconData = Icons.folder_open_rounded;

    if (isSearching) {
      message = 'No materials matching "$_searchQuery"';
      iconData = Icons.search_off_rounded;
    } else if (_selectedCategory == MaterialCategoryType.readingMaterial) {
      message = 'No reading materials in ${widget.courseCode} yet';
      iconData = Icons.menu_book_rounded;
    } else {
      message = 'No past questions in ${widget.courseCode} yet';
      iconData = Icons.assignment_outlined;
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 60.0, horizontal: 24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(iconData, size: 60, color: textMuted),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Interaction Hooks ---

  Future<void> _handlePinToggle(CourseMaterialItem item) async {
    final targetIndex = _allMaterials.indexWhere((m) => m.id == item.id);
    if (targetIndex == -1) return;

    final newPinnedState = !item.isPinned;

    // 1. Optimistic UI update
    setState(() {
      _allMaterials[targetIndex] = CourseMaterialItem(
        id: item.id,
        title: item.title,
        subtitle: item.subtitle,
        category: item.category,
        isPinned: newPinnedState,
      );
    });

    try {
      // 2. Save pin/unpin status in SharedPreferences via MaterialService
      if (newPinnedState) {
        // Find the corresponding raw AcademicMaterial object
        final rawMaterial = _rawMaterials.firstWhere(
          (m) => m.driveFileId == item.id,
        );
        await widget.materialService.pinMaterial(rawMaterial);
      } else {
        await widget.materialService.unpinMaterial(item.id);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(newPinnedState ? 'Pinned "${item.title}"' : 'Unpinned "${item.title}"'),
            backgroundColor: const Color(0xFFA46E3A),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      // 3. Rollback UI on local storage error
      if (mounted) {
        setState(() {
          _allMaterials[targetIndex] = item; // Revert back to original item
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update pin status: $e'),
            backgroundColor: const Color(0xFFB71C1C),
          ),
        );
      }
    }
  }

  Future<void> _handleRename(CourseMaterialItem item) async {
    final textController = TextEditingController(text: item.title);

    //1. Show Rename Dialog
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: backgroundColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Rename Material',
          style: TextStyle(fontWeight: FontWeight.bold, color: textDark),
        ),
        content: TextField(
          controller: textController,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Material Name',
            labelStyle: TextStyle(color: textMuted),
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: primaryTitleColor, width: 2),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: textMuted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, textController.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryTitleColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    textController.dispose();

    //2. Execute rename if name changed and isn't empty
    if(newName != null && newName.isNotEmpty && newName != item.title) {
      try{
        //Call google drive update
        await widget.materialService.renameMaterialById(
          fileId: item.id,
          newFileName: newName,
        );

        //Update Local State Immediately
        if(mounted) {
          setState(() {
            final index = _allMaterials.indexWhere((m) => m.id == item.id);
            if(index != -1) {
              _allMaterials[index] = CourseMaterialItem(
                id: item.id,
                title: newName,
                subtitle: item.subtitle,
                category: item.category,
                isPinned: item.isPinned,
              );
            }
          });
          ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Renamed to "$newName"'),
            backgroundColor: primaryTitleColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to rename: $e'),
            backgroundColor: const Color(0xFFB71C1C),
          ),
        );
      }
    }
  }
}

  Future<void> _handleDelete(CourseMaterialItem item) async {
    //1. Show a confirmation dialog before deleting
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text ('Delete material'),
        content: Text('Are you sure you want to delete ${item.title}? THis action can not be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Color(0xFFB71C1C))),
          )
      ],
      )
    );

    if(confirm != true) return;

      // 2. Save index for potential rollback
    final originalIndex = _allMaterials.indexWhere((m) => m.id == item.id);
    if (originalIndex == -1) return;

    // 3. Optimistic local removal
    setState(() {
      _allMaterials.removeAt(originalIndex);
    });

    try {
      // 4. Delete file from Google Drive
      await widget.materialService.deleteMaterial(item.id);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Deleted "${item.title}"'),
            backgroundColor: const Color(0xFFA46E3A),
          ),
        );
      }
    } catch (e) {
      // 5. Revert UI if Google Drive request fails
      if (mounted) {
        setState(() {
          _allMaterials.insert(originalIndex, item);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete file: $e'),
            backgroundColor: const Color(0xFFB71C1C),
          ),
        );
      }
    }
  }
}