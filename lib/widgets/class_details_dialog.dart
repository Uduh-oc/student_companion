import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:student_companion/models/timetable_models.dart';

class ClassDetailsDialog extends StatelessWidget {
  final ScheduledClassModel classModel;
  final Function(ScheduledClassModel selectedClass, String suggestedVenue)? onVenueSuggestion;

  const ClassDetailsDialog({
    super.key,
    required this.classModel,
    this.onVenueSuggestion,
  });

  void _showVenueSuggestionPrompt(BuildContext context) {
    final TextEditingController controller = TextEditingController(text: classModel.venue.contains('TBD') ? '' : classModel.venue);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFAF6F0),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Suggest Venue Correction',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF2B2119)),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Enter the correct venue for ${classModel.courseCode}:',
              style: const TextStyle(fontSize: 14, color: Color(0xFF665A4E)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: InputDecoration(
                hintText: 'e.g. Computer Lab B',
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2CBB4)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2CBB4)),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF8B5E34),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                Navigator.pop(ctx); // Close prompt
                Navigator.pop(context); // Close details modal
                onVenueSuggestion?.call(classModel, text);
              }
            },
            child: const Text('Submit', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFAF6F0),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE8D3BF), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.15),
                blurRadius: 20,
                offset: const Offset(0, 10),
              )
            ],
          ),
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Course Code Badge & Units
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEBC7A4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      classModel.courseCode,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2B2119),
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Text(
                    '${classModel.units} Units',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[700],
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Full Title
              Text(
                classModel.courseTitle,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2B2119),
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 20),

              const Divider(color: Color(0xFFE2CBB4), height: 1),
              const SizedBox(height: 20),

              // Details Grid
              _buildDetailRow(Icons.schedule_rounded, 'Time', '${classModel.startTime} - ${classModel.endTime}'),
              if (classModel.duration.isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildDetailRow(Icons.timer_outlined, 'Duration', classModel.duration),
              ],
              const SizedBox(height: 12),
              _buildDetailRow(
                Icons.location_on_outlined,
                'Venue',
                classModel.venue,
                isWarning: classModel.venue.contains('TBD'),
              ),

              const SizedBox(height: 28),

              // Action Button: Suggest Venue Correction
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF8B5E34), width: 1.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    foregroundColor: const Color(0xFF8B5E34),
                  ),
                  onPressed: () => _showVenueSuggestionPrompt(context),
                  icon: const Icon(Icons.edit_location_alt_outlined, size: 20),
                  label: const Text(
                    'Suggest Venue Correction',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value, {bool isWarning = false}) {
    return Row(
      children: [
        Icon(icon, size: 20, color: isWarning ? Colors.orange[800] : const Color(0xFF8B5E34)),
        const SizedBox(width: 12),
        Text(
          '$label: ',
          style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF665A4E), fontSize: 14),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isWarning ? Colors.orange[900] : const Color(0xFF2B2119),
              fontSize: 14,
            ),
          ),
        ),
      ],
    );
  }
}