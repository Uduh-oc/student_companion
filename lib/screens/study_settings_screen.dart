import 'package:flutter/material.dart';
import '../models/study_day.dart';
import '../models/study_settings_model.dart';
import '../services/study_settings_service.dart';

class StudySettingsScreen extends StatefulWidget {
  final StudySettingsService settingsService;

  const StudySettingsScreen({
    super.key,
    required this.settingsService,
  });

  @override
  State<StudySettingsScreen> createState() => _StudySettingsScreenState();
}

class _StudySettingsScreenState extends State<StudySettingsScreen> {
  StudySettingsModel? _originalSettings;
  StudySettingsModel? _workingSettings;
  List<String> _registeredCourses = [];

  int _selectedDayIndex = 0;
  bool _isLoading = true;
  bool _isSaving = false;

  // Theme Colors based on design spec
  static const _bgColor = Color(0xFFEEEBE3);
  static const _cardColor = Color(0xFFF3D4B5);
  static const _tileColor = Colors.white;
  static const _primaryBtnColor = Color(0xFFF1D4B3);
  static const _secondaryBtnColor = Color(0xFFC0C0C0);
  static const _textColor = Color(0xFF2C221E);

  static const List<String> _allWeekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday'
  ];

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    try {
      // 1. Fetch settings (service internally handles course hydration)
      final settings = await widget.settingsService.getSettings();

      setState(() {
        _registeredCourses = settings.difficultyRatings.keys.toList();
        _originalSettings = settings;
        _workingSettings = settings.copyWith();
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        _showSnackBar('Failed to load study settings: $e', isError: true);
        setState(() => _isLoading = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // INTERACTION HANDLERS
  // ---------------------------------------------------------------------------

  void _onPreviousDay() {
    if (_workingSettings == null || _workingSettings!.studyDays.isEmpty) return;
    setState(() {
      _selectedDayIndex =
          (_selectedDayIndex - 1 + _workingSettings!.studyDays.length) %
              _workingSettings!.studyDays.length;
    });
  }

  void _onNextDay() {
    if (_workingSettings == null || _workingSettings!.studyDays.isEmpty) return;
    setState(() {
      _selectedDayIndex =
          (_selectedDayIndex + 1) % _workingSettings!.studyDays.length;
    });
  }

  Future<void> _onAddDay() async {
    if (_workingSettings == null) return;

    final existingDays =
        _workingSettings!.studyDays.map((d) => d.dayName).toSet();
    final availableDays =
        _allWeekdays.where((d) => !existingDays.contains(d)).toList();

    if (availableDays.isEmpty) {
      _showSnackBar('All days of the week have already been added.');
      return;
    }

    final selectedDay = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Add Study Day'),
        children: availableDays
            .map((day) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, day),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Text(day, style: const TextStyle(fontSize: 16)),
                  ),
                ))
            .toList(),
      ),
    );

    if (selectedDay != null) {
      // Set default valid start times per day window rules
      String defaultStartTime = '18:00';
      if (selectedDay == 'Saturday') defaultStartTime = '10:00';
      if (selectedDay == 'Sunday') defaultStartTime = '16:00';

      final newDay = StudyDay(
        dayName: selectedDay,
        startTime: defaultStartTime,
        durationMinutes: 45,
      );

      final updatedDays = List<StudyDay>.from(_workingSettings!.studyDays)
        ..add(newDay);

      setState(() {
        _workingSettings = _workingSettings!.copyWith(studyDays: updatedDays);
        _selectedDayIndex = updatedDays.length - 1;
      });
    }
  }

  Future<void> _onDeleteCurrentDay() async {
    if (_workingSettings == null || _workingSettings!.studyDays.isEmpty) return;

    final currentDay = _workingSettings!.studyDays[_selectedDayIndex];

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Study Day?'),
        content: Text('Are you sure you want to remove ${currentDay.dayName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final updatedDays = List<StudyDay>.from(_workingSettings!.studyDays)
        ..removeAt(_selectedDayIndex);

      setState(() {
        _workingSettings = _workingSettings!.copyWith(studyDays: updatedDays);
        if (_selectedDayIndex >= updatedDays.length && updatedDays.isNotEmpty) {
          _selectedDayIndex = updatedDays.length - 1;
        } else {
          _selectedDayIndex = 0;
        }
      });
    }
  }

  Future<void> _onPickStartTime(StudyDay day) async {
    final currentParts = day.startTime.split(':');
    final initialTime = TimeOfDay(
      hour: int.tryParse(currentParts[0]) ?? 18,
      minute: int.tryParse(currentParts[1]) ?? 0,
    );

    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );

    if (picked != null) {
      final formattedTime =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';

      final updatedDay = day.copyWith(startTime: formattedTime);
      _updateDayAtCurrentIndex(updatedDay);
    }
  }

  Future<void> _onPickDuration(StudyDay day) async {
    final allowedDurations = [30, 45, 60, 90, 120];

    final picked = await showModalBottomSheet<int>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: Text(
                'Select Duration',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
            ...allowedDurations.map((dur) => ListTile(
                  title: Text('$dur mins'),
                  trailing: day.durationMinutes == dur
                      ? const Icon(Icons.check, color: Colors.brown)
                      : null,
                  onTap: () => Navigator.pop(context, dur),
                )),
          ],
        ),
      ),
    );

    if (picked != null) {
      final updatedDay = day.copyWith(durationMinutes: picked);
      _updateDayAtCurrentIndex(updatedDay);
    }
  }

  void _updateDayAtCurrentIndex(StudyDay updatedDay) {
    final updatedDays = List<StudyDay>.from(_workingSettings!.studyDays);
    updatedDays[_selectedDayIndex] = updatedDay;
    setState(() {
      _workingSettings = _workingSettings!.copyWith(studyDays: updatedDays);
    });
  }

  void _onDifficultyChanged(String courseCode, int newRating) {
    final updatedRatings =
        Map<String, int>.from(_workingSettings!.difficultyRatings);
    updatedRatings[courseCode] = newRating;
    setState(() {
      _workingSettings =
          _workingSettings!.copyWith(difficultyRatings: updatedRatings);
    });
  }

  Future<void> _onSaveSettings() async {
    if (_workingSettings == null) return;

    if (!widget.settingsService
        .hasChanges(_originalSettings!, _workingSettings!)) {
      _showSnackBar('No changes detected.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.settingsService.saveSettings(_workingSettings!);
      setState(() {
        _originalSettings = _workingSettings;
        _isSaving = false;
      });
      _showSnackBar('Study settings saved successfully!');
    } catch (e) {
      setState(() => _isSaving = false);
      _showErrorDialog('Validation Error', e.toString());
    }
  }

  Future<void> _onRestoreDefaults() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore Default Settings?'),
        content: const Text(
          'This will reset your study schedule and difficulty ratings in this workspace.'
          'Changes will only be saved when you tap "Save settings".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _isSaving = true);
      try {
        final defaults = await widget.settingsService.getDefaultSettings(
          registeredCourses: _registeredCourses,
        );
        setState(() {
          _workingSettings = defaults;
          _selectedDayIndex = 0;
        });
        _showSnackBar('Defaults applied. Tap "Save settings" to commit changes.');
      } catch (e) {
        setState(() => _isSaving = false);
        _showSnackBar('Failed to restore defaults: $e', isError: true);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // BUILD METHOD & UI COMPONENTS
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_hasUnsavedChanges(),
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldLeave = await _showUnsavedChangesDialog();
        if (shouldLeave && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: _bgColor,
        body: SafeArea(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: _textColor))
              : SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24.0, vertical: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeader(),
                      const SizedBox(height: 28),
                      _buildStudyScheduleSection(),
                      const SizedBox(height: 28),
                      _buildCourseDifficultySection(),
                      const SizedBox(height: 24),
                      _buildNotificationsTile(),
                      const SizedBox(height: 36),
                      _buildActionButtons(),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        GestureDetector(
          onTap: () async {
            if (_hasUnsavedChanges()) {
              final leave = await _showUnsavedChangesDialog();
              if (leave && mounted) Navigator.pop(context);
            } else {
              Navigator.pop(context);
            }
          },
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _cardColor.withOpacity(0.6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.arrow_back_ios_new,
                size: 18, color: _textColor),
          ),
        ),
        const SizedBox(width: 16),
        const Text(
          'Study Settings',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: _textColor,
          ),
        ),
      ],
    );
  }

  Widget _buildStudyScheduleSection() {
    final hasDays = _workingSettings!.studyDays.isNotEmpty;
    final currentDay = hasDays ? _workingSettings!.studyDays[_selectedDayIndex] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Study Schedule',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: _textColor,
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onLongPress: hasDays ? _onDeleteCurrentDay : null,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _cardColor,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              children: [
                // Day Selector Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left, color: _textColor),
                      onPressed: hasDays ? _onPreviousDay : null,
                    ),
                    Text(
                      currentDay?.dayName ?? 'No Days Configured',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: _textColor,
                      ),
                    ),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_right, color: _textColor),
                          onPressed: hasDays ? _onNextDay : null,
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle, color: _textColor),
                          onPressed: _onAddDay,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (hasDays && currentDay != null) ...[
                  // Start Time Tile
                  GestureDetector(
                    onTap: () => _onPickStartTime(currentDay),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 16),
                      decoration: BoxDecoration(
                        color: _tileColor,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Start time',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _textColor,
                            ),
                          ),
                          Text(
                            _format24To12Hour(currentDay.startTime),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: _textColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Duration Tile
                  GestureDetector(
                    onTap: () => _onPickDuration(currentDay),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 16),
                      decoration: BoxDecoration(
                        color: _tileColor,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Duration',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _textColor,
                            ),
                          ),
                          Text(
                            '${currentDay.durationMinutes} mins',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: _textColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text('Tap + to add a study day slot.'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCourseDifficultySection() {
    final ratings = _workingSettings!.difficultyRatings;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Course Difficulty',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: _textColor,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.circular(24),
          ),
          child: ratings.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(12.0),
                  child: Text('No registered courses found.'),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: ratings.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final courseCode = ratings.keys.elementAt(index);
                    final currentRating = ratings[courseCode] ?? 2;

                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 8),
                      decoration: BoxDecoration(
                        color: _tileColor,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            courseCode,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: _textColor,
                            ),
                          ),
                          DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: currentRating,
                              icon: const Icon(Icons.arrow_drop_down_circle,
                                  color: _textColor),
                              items: const [
                                DropdownMenuItem(
                                    value: 1, child: Text('Easy')),
                                DropdownMenuItem(
                                    value: 2, child: Text('Medium')),
                                DropdownMenuItem(
                                    value: 3, child: Text('Hard')),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  _onDifficultyChanged(courseCode, val);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildNotificationsTile() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Notifications',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: _textColor,
            ),
          ),
          Switch(
            value: _workingSettings!.notificationsEnabled,
            activeColor: Colors.white,
            activeTrackColor: _textColor,
            onChanged: (val) {
              setState(() {
                _workingSettings =
                    _workingSettings!.copyWith(notificationsEnabled: val);
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryBtnColor,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            onPressed: _isSaving ? null : _onSaveSettings,
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: _textColor),
                  )
                : const Text(
                    'Save settings',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _textColor,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _secondaryBtnColor,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            onPressed: _isSaving ? null : _onRestoreDefaults,
            child: const Text(
              'Restore Default settings',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: _textColor,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // UTILITY HELPERS
  // ---------------------------------------------------------------------------

  bool _hasUnsavedChanges() {
    if (_originalSettings == null || _workingSettings == null) return false;
    return widget.settingsService
        .hasChanges(_originalSettings!, _workingSettings!);
  }

  String _format24To12Hour(String time24) {
    final parts = time24.split(':');
    if (parts.length != 2) return time24;
    int hour = int.tryParse(parts[0]) ?? 0;
    final minute = parts[1];

    final period = hour >= 12 ? 'PM' : 'AM';
    if (hour == 0) hour = 12;
    if (hour > 12) hour -= 12;

    return '$hour:$minute $period';
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.black87,
      ),
    );
  }

  void _showErrorDialog(String title, String content) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<bool> _showUnsavedChangesDialog() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unsaved Changes'),
        content: const Text(
          'You have unsaved study settings. Do you want to discard your changes and leave?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}