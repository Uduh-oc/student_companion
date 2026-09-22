import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

class StudentQrPassport extends StatelessWidget {
  final Map<String, String> qrDataBundle;
  final Color brandColor;
  final double size;

  const StudentQrPassport({
    super.key,
    required this.qrDataBundle,
    required this.brandColor,
    this.size = 90.0,
  });

  String _buildQrPayloadString() {
    final String name = qrDataBundle['fullName'] ?? 'Tech-U Student';
    final String id = qrDataBundle['identifier'] ?? 'PENDING';
    final String dept = qrDataBundle['department'] ?? 'Unassigned';
    final String level = qrDataBundle['level'] ?? '100 Level';

    return "STU-PASSPORT\n"
           "Name: $name\n"
           "ID: $id\n"
           "Dept: $dept\n"
           "Level: $level";
  }

  @override
  Widget build(BuildContext context) {
    final String dynamicPayload = _buildQrPayloadString();

    return Tooltip(
      message: "Long-press to view embedded credentials passport",
      preferBelow: false,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: QrImageView(
          data: dynamicPayload,
          version: QrVersions.auto,
          size: size,
          // Changing shapes from .square to .circle for a smooth, rounded aesthetic
          eyeStyle: QrEyeStyle(
            eyeShape: QrEyeShape.circle, 
            color: brandColor,
          ),
          dataModuleStyle: QrDataModuleStyle(
            dataModuleShape: QrDataModuleShape.circle, 
            color: brandColor,
          ),
          embeddedImage: const AssetImage('assets/images/techu_logo_gear.png'),
          embeddedImageStyle: const QrEmbeddedImageStyle(
            size: Size(18, 18),
          ),
          errorStateBuilder: (context, err) => Center (
            child: Column (children: [
              Icon(Icons.error_outline, color: Color(0xFFE53935)),
              Text('Error: $err')
            ]),
          ),
        ),
      ),
    );
  }
}