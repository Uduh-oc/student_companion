// ignore: unused_import
import 'package:flutter/foundation.dart';

enum ResourceType {
  localFile,
  webUrl,
}

class MaterialResource {
  final String pathOrUrl;
  final ResourceType type;
  final String mimeType;
  final String fileName;
  final int? fileSize;

  MaterialResource({
    required this.pathOrUrl,
    required this.type,
    required this.mimeType,
    required this.fileName,
    this.fileSize,
  });

  bool get isLocalFile => type == ResourceType.localFile;
  bool get isWebUrl => type == ResourceType.webUrl;
}