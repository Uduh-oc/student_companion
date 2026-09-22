// lib/screens/study_planner_screen.dart

import 'package:flutter/material.dart';
import 'package:student_companion/services/study_settings_service.dart';
import '../models/study_plan_model.dart';
import '../models/study_session_model.dart';
import '../services/study_planner_service.dart';
import '../screens/study_settings_screen.dart';

enum SessionStatus { upcoming, active, completed, none }

class StudyPlannerScreen extends StatefulWidget {
  final StudyPlannerService? plannerService;

  const StudyPlannerScreen({
    super.key,
    this.plannerService,
  });

  @override
  State<StudyPlannerScreen> createState() => _StudyPlannerScreenState();
}

class _StudyPlannerScreenState extends State<StudyPlannerScreen> {
  late final StudyPlannerService _plannerService;

  StudyPlanModel? _studyPlan;
  bool _isLoading = true;
  String? _errorMessage;

  // Color Palette
  static const Color _backgroundColor = Color(0xFFEFEFEF);
  static const Color _accentBeige = Color(0xFFF1D5BD);
  static const Color _innerBoxColor = Color(0xFFE8E8E8);
  static const Color _primaryTextColor = Color(0xFF231F20);
  static const Color _headingTextColor = Color(0xFFB58A63);
  static const Color _subtextColor = Color(0xFF8A7563);

  static const Map<int, String> _weekdayNames = {
    DateTime.monday: 'Monday',
    DateTime.tuesday: 'Tuesday',
    DateTime.wednesday: 'Wednesday',
    DateTime.thursday: 'Thursday',
    DateTime.friday: 'Friday',
    DateTime.saturday: 'Saturday',
    DateTime.sunday: 'Sunday',
  };

  static const Map<String, int> _dayToWeekday = {
    'Monday': DateTime.monday,
    'Tuesday': DateTime.tuesday,
    'Wednesday': DateTime.wednesday,
    'Thursday': DateTime.thursday,
    'Friday': DateTime.friday,
    'Saturday': DateTime.saturday,
    'Sunday': DateTime.sunday,
  };

  @override
  void initState() {
    super.initState();
    _plannerService = widget.plannerService ??
        StudyPlannerService(
          settingsService: StudySettingsService(),
        );
    _loadPlan();
  }

  Future<void> _loadPlan() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final plan = await _plannerService.getCurrentWeekPlan();
      if (mounted) {
        setState(() {
          _studyPlan = plan;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Unable to load study plan.';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _navigateToSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => StudySettingsScreen(
          settingsService: StudySettingsService(),
        ),
      ),
    );
    _loadPlan();
  }

  // ---------------------------------------------------------------------------
  // PRESENTATION & SESSION STATUS DERIVATIONS
  // ---------------------------------------------------------------------------

  String get _todayDayName => _weekdayNames[DateTime.now().weekday] ?? 'Monday';

  bool _isValidSession(StudySessionModel? session) {
    return session != null && session.courseCode.trim().isNotEmpty;
  }

  StudySessionModel? get _todaySession {
    if (_studyPlan == null || _studyPlan!.sessions.isEmpty) return null;

    try {
      return _studyPlan!.sessions.firstWhere(
        (s) => s.dayName.toLowerCase() == _todayDayName.toLowerCase(),
      );
    } catch (_) {
      return null;
    }
  }

  StudySessionModel? get _nextSession {
    if (_studyPlan == null || _studyPlan!.sessions.isEmpty) return null;

    final currentWeekday = DateTime.now().weekday;

    final sortedSessions = List<StudySessionModel>.from(_studyPlan!.sessions)
      ..sort((a, b) {
        final wA = _dayToWeekday[a.dayName] ?? 0;
        final wB = _dayToWeekday[b.dayName] ?? 0;
        return wA.compareTo(wB);
      });

    // 1. Upcoming session strictly after today in current week
    for (final session in sortedSessions) {
      final sessionWeekday = _dayToWeekday[session.dayName] ?? 0;
      if (sessionWeekday > currentWeekday) {
        return session;
      }
    }

    // 2. Fallback to earliest scheduled session for next week
    if (sortedSessions.isNotEmpty) {
      return sortedSessions.first;
    }

    return null;
  }

  /// Calculates whether a session is upcoming, active, or completed relative to current time
  SessionStatus _getSessionStatus(StudySessionModel? session) {
    if (!_isValidSession(session)) return SessionStatus.none;

    final now = DateTime.now();
    final timeParts = session!.startTime.split(':');
    if (timeParts.length != 2) return SessionStatus.none;

    final hour = int.tryParse(timeParts[0]) ?? 0;
    final minute = int.tryParse(timeParts[1]) ?? 0;

    final start = DateTime(now.year, now.month, now.day, hour, minute);
    final end = start.add(Duration(minutes: session.durationMinutes));

    if (now.isBefore(start)) {
      return SessionStatus.upcoming;
    } else if (now.isAfter(end)) {
      return SessionStatus.completed;
    } else {
      return SessionStatus.active;
    }
  }

  /// Calculates dynamic relative countdown text for an upcoming session
  String _getCountdownText(StudySessionModel session) {
    final now = DateTime.now();
    final timeParts = session.startTime.split(':');
    if (timeParts.length != 2) return '${session.courseCode} at ${session.startTime}';

    final hour = int.tryParse(timeParts[0]) ?? 0;
    final minute = int.tryParse(timeParts[1]) ?? 0;
    final start = DateTime(now.year, now.month, now.day, hour, minute);

    final diff = start.difference(now);
    final hours = diff.inHours;
    final minutes = diff.inMinutes % 60;

    if (hours > 0 && minutes > 0) {
      return '${session.courseCode} in ${hours}h ${minutes}m';
    } else if (hours > 0) {
      return '${session.courseCode} in ${hours}h';
    } else if (minutes > 0) {
      return '${session.courseCode} in ${minutes}m';
    } else {
      return '${session.courseCode} starting now';
    }
  }

  /// Computes top header subtext based on current session state
  String _getDynamicHeaderSubtext(
      StudySessionModel? today, StudySessionModel? next) {
    final status = _getSessionStatus(today);

    // 1. If today's session is UPCOMING -> show countdown
    if (status == SessionStatus.upcoming) {
      return _getCountdownText(today!);
    }

    // 2. If today's session is ACTIVE or COMPLETED -> show next session schedule
    if (_isValidSession(next)) {
      return "${next!.dayName}'s schedule ${next.courseCode} ${next.startTime}";
    }

    return 'No upcoming study sessions';
  }

  // ---------------------------------------------------------------------------
  // BUILD METHODS
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      body: SafeArea(
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: _headingTextColor),
      );
    }

    final today = _todaySession;
    final next = _nextSession;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTopHeader(today, next),
          const SizedBox(height: 28),
          if (_errorMessage != null)
            _buildErrorContent()
          else if (_studyPlan == null || _studyPlan!.sessions.isEmpty)
            _buildEmptyContent()
          else ...[
            _buildTodayCard(today),
            const SizedBox(height: 20),
            _buildNextCard(next),
            const SizedBox(height: 36),
            _buildAdjustSettingsButton(),
          ],
        ],
      ),
    );
  }

  Widget _buildTopHeader(StudySessionModel? today, StudySessionModel? next) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            GestureDetector(
              onTap: () => Navigator.maybePop(context),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _accentBeige,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 18,
                  color: _primaryTextColor,
                ),
              ),
            ),
            const SizedBox(width: 16),
            const Text(
              'Study Planner',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                color: _headingTextColor,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const Text(
          'Next Session',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: _subtextColor,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _getDynamicHeaderSubtext(today, next),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: _headingTextColor,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyContent() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40.0, horizontal: 12.0),
      child: Column(
        children: [
          const Text(
            'No Study Plan Available',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: _primaryTextColor,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Configure your study settings to generate a weekly study plan.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: _subtextColor,
            ),
          ),
          const SizedBox(height: 32),
          _buildAdjustSettingsButton(),
        ],
      ),
    );
  }

  Widget _buildErrorContent() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40.0, horizontal: 12.0),
      child: Center(
        child: Column(
          children: [
            Text(
              _errorMessage ?? 'Unable to load study plan.',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: _primaryTextColor,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _accentBeige,
                foregroundColor: _primaryTextColor,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _loadPlan,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTodayCard(StudySessionModel? session) {
    final hasSession = _isValidSession(session);
    final status = _getSessionStatus(session);

    String courseTitle = session?.courseCode ?? '';
    if (status == SessionStatus.completed) {
      courseTitle = '$courseTitle (Completed)';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
      decoration: BoxDecoration(
        color: _accentBeige,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          const Text(
            "Today's Study Plan",
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: _primaryTextColor,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            decoration: BoxDecoration(
              color: _innerBoxColor,
              borderRadius: BorderRadius.circular(18),
            ),
            child: hasSession
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          courseTitle,
                          style: TextStyle(
                            fontSize: status == SessionStatus.completed ? 20 : 24,
                            fontWeight: FontWeight.bold,
                            color: status == SessionStatus.completed
                                ? _subtextColor
                                : _primaryTextColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            session!.startTime,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: _primaryTextColor,
                            ),
                          ),
                          Text(
                            '${session.durationMinutes} mins',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: _subtextColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  )
                : const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Text(
                        'No study session scheduled today',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: _primaryTextColor,
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildNextCard(StudySessionModel? session) {
    final hasSession = _isValidSession(session);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
      decoration: BoxDecoration(
        color: _accentBeige,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          const Text(
            'Next Study Plan',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: _primaryTextColor,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            decoration: BoxDecoration(
              color: _innerBoxColor,
              borderRadius: BorderRadius.circular(18),
            ),
            child: hasSession
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session!.dayName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _primaryTextColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            session.courseCode,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: _primaryTextColor,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            session.startTime,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: _primaryTextColor,
                            ),
                          ),
                          Text(
                            '${session.durationMinutes} mins',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: _subtextColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  )
                : const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Text(
                        'No upcoming study sessions',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: _primaryTextColor,
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdjustSettingsButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: _accentBeige,
          foregroundColor: _primaryTextColor,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        onPressed: _navigateToSettings,
        child: const Text(
          'Adjust Study Settings',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: _primaryTextColor,
          ),
        ),
      ),
    );
  }
}