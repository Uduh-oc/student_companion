import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';


import '../models/academic_material.dart';
import '../models/material_resource.dart';
import '../services/material_service.dart';
import '../utils/web_iframe_helper.dart';

class MaterialViewerScreen extends StatefulWidget {
  final MaterialResource resource;

  const MaterialViewerScreen({
    Key? key,
    required this.resource,
  }) : super(key: key);

  /// 🚀 STATIC LAUNCH ORCHESTRATOR
  /// Called by any UI screen (AcademicsScreen, MyMaterialsScreen, CourseScreen, Search)
  /// Handles loading dialogs, downloading/caching, web links, error alerts, and navigation.
  static Future<void> launch(
    BuildContext context, {
    required AcademicMaterial material,
    required MaterialService? materialService,
    String? courseCode,
  }) async {
    if (materialService == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Material service is unavailable.')),
      );
      return;
    }

    // 1. Show non-blocking loading indicator dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Center(
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                'Opening ${material.fileName}...',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );

    try {
      // 2. Resolve/download material resource
      final resource = await materialService.openMaterial(
        material,
        courseCode: courseCode,
      );

      // 3. Close loading dialog safely
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();

        // 4. Branch based on file extension and platform
        final ext = resource.fileName.split('.').last.toLowerCase();
        final isOfficeFile = ['docx', 'doc', 'pptx', 'ppt', 'xlsx', 'xls'].contains(ext);

        if (!kIsWeb && resource.isLocalFile && isOfficeFile) {
          // 📱 Office File on Mobile -> Delegate to External App (WPS Office, Word, etc.)
          final result = await OpenFilex.open(resource.pathOrUrl);

          if (result.type != ResultType.done && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Could not launch app: ${result.message}'),
                backgroundColor: Colors.orangeAccent,
              ),
            );
          }
        } else {
          // 📄 PDF, Image, or Web Preview -> Open inside Student Companion
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => MaterialViewerScreen(resource: resource),
            ),
          );
        }
      }
    } catch (e) {
      // Dismiss loading dialog if download or parsing fails
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open material: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  State<MaterialViewerScreen> createState() => _MaterialViewerScreenState();
}

class _MaterialViewerScreenState extends State<MaterialViewerScreen> {
  @override
  Widget build(BuildContext context) {
    final resource = widget.resource;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          resource.fileName,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showMaterialInfo(context, resource),
          ),
        ],
      ),
      body: SafeArea(
        child: resource.isWebUrl
            ? _buildWebPreview(resource)
            : _buildLocalFileViewer(resource),
      ),
    );
  }

  /// 🌐 Web rendering branch
  Widget _buildWebPreview(MaterialResource resource) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: Colors.black12,
      child: buildDriveIframe(resource.pathOrUrl),
    );
  }

  /// 📱 Mobile / Desktop rendering branch
  Widget _buildLocalFileViewer(MaterialResource resource) {
    final fileExists = File(resource.pathOrUrl);

    if (!fileExists.existsSync()) {
      return const Center(
        child: Text('File not found on device memory.'),
      );
    }

    final ext = resource.fileName.split('.').last.toLowerCase();
    final isPdf = ext == 'pdf';
    final isImage = ['jpg', 'jpeg', 'png', 'webp', 'gif'].contains(ext);

    if(isPdf) {
      return PDFView(
        filePath: resource.pathOrUrl,
        enableSwipe: true,
        swipeHorizontal: false,
        autoSpacing: true,
        pageFling: true,
        onError: (error) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Error loading PDF: $error')),
            );
          }
        },
      );
    }

    if(isImage) {
      return InteractiveViewer(
        minScale: 0.5,
        maxScale: 4.0,
        child: Center(
          child: Image.file(
            fileExists,
            fit: BoxFit.contain,
        ),
      ),
      );
    }


    // 3. Fallback for unhandled local formats
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.insert_drive_file, size: 64, color: Colors.blueGrey),
          const SizedBox(height: 16),
          Text(
            resource.fileName,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Format not supported for in-app preview.',
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  /// Helper to display file details bottom sheet
  void _showMaterialInfo(BuildContext context, MaterialResource resource) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                resource.fileName,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const Divider(height: 24),
              _buildInfoRow('Type:', resource.isWebUrl ? 'Web Link' : 'Cached Local File'),
              _buildInfoRow('Mime:', resource.mimeType),
              if (resource.fileSize != null)
                _buildInfoRow('Size:', '${(resource.fileSize! / (1024 * 1024)).toStringAsFixed(2)} MB'),
              _buildInfoRow('Location:', resource.pathOrUrl),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: Text(value, style: TextStyle(color: Colors.grey.shade800)),
          ),
        ],
      ),
    );
  }
}