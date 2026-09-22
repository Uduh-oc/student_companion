import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:student_companion/services/registration_service.dart';

class CourseRegistrationScreen extends StatefulWidget {
  final String studentDepartment;
  final String studentUid;
  final int studentLevel;

  const CourseRegistrationScreen({
    super.key, 
    required this.studentDepartment,
    required this.studentUid,
    required this.studentLevel
  });

  @override
  State<CourseRegistrationScreen> createState() => _CourseRegistrationScreenState();
}

class _CourseRegistrationScreenState extends State<CourseRegistrationScreen> {
  final RegistrationService _registrationService = RegistrationService();
  
  // Selection & Math State Tracker Variables
  final Map<String, Map<String, dynamic>> _selectedCourses = {};
  int _totalSelectedUnits = 0;
  
  // Pipeline Performance Tracking States
  Map<String, dynamic>? _validatedConfig;
  List<DocumentSnapshot> _fetchedCourses = [];
  bool _isLoadingPipeline = true;
  String? _errorMessage;
  bool _isApprovedAndLocked = false;
  bool _isEditingExisting = false; // Tracks if we are modifying an existing draft

  // Brand Identity Design Palette
  static const Color brandPrimaryRed = Color(0xFFC62828);
  static const Color brandTanBg = Color(0xFFF2EFE9);
  static const Color brandPillOrange = Color(0xFFF5B070);

  @override
  void initState() {
    super.initState();
    _runInitializationPipeline();
  }

  /// Combined pipeline: Validates eligibility, checks for pre-existing records, then fetches courses
  Future<void> _runInitializationPipeline() async {
    try {
      // 1. Run your network calendar eligibility verification once
      final config = await _registrationService.validateRegistrationEligibility(widget.studentDepartment);
      
      if (!mounted) return;

      if (config['isEligible'] == true) {
        final String activeSemester = config['semester'];
        final String academicYear = config['academicYear'];
        
        // Target Document ID format matching your submission rule layout: "2026.2027_Second"
        final String semesterDocId = "${academicYear.replaceAll('/', '.')}_$activeSemester";

        // 2. Check if a registration document already exists for this student/semester
        final existingDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.studentUid)
            .collection('registeredCourses')
            .doc(semesterDocId)
            .get();

        // 3. Compile the available master course directory data
        final snapshot = await FirebaseFirestore.instance
            .collection('courses')
            .where('departments', arrayContains: widget.studentDepartment)
            .where('level', isEqualTo: widget.studentLevel)
            .where('semester', isEqualTo: activeSemester)
            .get();

        if (!mounted) return;

        // 4. Parse pre-existing records back into state if found
        if (existingDoc.exists) {
          _isEditingExisting = true;
          final data = existingDoc.data() as Map<String, dynamic>;
          final bool approved = data['isApproved'] ?? false;
          final List<dynamic> savedCourses = data['courses'] ?? [];

          int runningUnitsTotal = 0;
          
          // Remap saved array maps into your reactive UI selection matrix
          for (var courseObj in savedCourses) {
            final String cId = courseObj['courseId'] ?? '';
            if (cId.isNotEmpty) {
              _selectedCourses[cId] = {
                'courseCode': courseObj['courseCode'],
                'courseTitle': courseObj['courseTitle'],
                'units': courseObj['units'],
              };
              runningUnitsTotal += (courseObj['units'] as num).toInt();
            }
          }

          setState(() {
            _totalSelectedUnits = runningUnitsTotal;
            _isApprovedAndLocked = approved;
          });
        }

        setState(() {
          _validatedConfig = config;
          _fetchedCourses = snapshot.docs;
          _isLoadingPipeline = false;
        });
      } else {
        setState(() {
          _errorMessage = config['message'] ?? 'Not eligible for registration.';
          _isLoadingPipeline = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to establish connection to the school terminal server.';
        _isLoadingPipeline = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: brandTanBg,
      appBar: AppBar(
        title: const Text(
          'Course Registration',
          style: TextStyle(fontWeight: FontWeight.bold, color: brandTanBg),
        ),
        backgroundColor: brandPrimaryRed,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white, // Matches your title text styling
            size: 20, // Clean proportion for the iOS-style arrow
          ),
          onPressed: () {
            Navigator.pop(context);
          },
        ),
      ),
      body: _isLoadingPipeline
          ? const Center(
              child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(brandPrimaryRed)),
            )
          : _errorMessage != null
              ? _buildErrorState(_errorMessage!)
              : _buildRegistrationInterface(
                  academicYear: _validatedConfig!['academicYear'],
                  semester: _validatedConfig!['semester'],
                  minUnits: _validatedConfig!['minUnits'],
                  maxUnits: _validatedConfig!['maxUnits'],
                ),
    );
  }

  /// Reusable interface widget rendered only when calibration states pass successfully
  Widget _buildRegistrationInterface({
    required String academicYear,
    required String semester,
    required int minUnits,
    required int maxUnits,
  }) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner Info Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isApprovedAndLocked 
                    ? Colors.green.withOpacity(0.4) 
                    : brandPillOrange.withOpacity(0.4), 
                width: 1.5
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start, // 👈 Aligns items cleanly if text wraps
                  children: [
                    // 👇 Wrap the text in Expanded to prevent horizontal push/overflow bounds
                    Expanded(
                      child: Text(
                        '$semester Semester $academicYear Session',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: brandPrimaryRed),
                      ),
                    ),
                    const SizedBox(width: 8), // Gives a little breathing gap between the components
                    // Visual Approval Status Indicator Tag
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _isApprovedAndLocked ? Colors.green[50] : Colors.orange[50],
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _isApprovedAndLocked ? 'APPROVED' : (_isEditingExisting ? 'PENDING DRAFT' : 'NEW FORM'),
                        style: TextStyle(
                          fontWeight: FontWeight.bold, 
                          color: _isApprovedAndLocked ? Colors.green[700] : Colors.orange[800], 
                          fontSize: 11
                        ),
                      ),
                    )
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: brandPillOrange,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Limits: $minUnits - $maxUnits Units',
                        style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black87, fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      widget.studentDepartment,
                      style: TextStyle(color: Colors.grey[700], fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Available Courses',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
          ),
          const SizedBox(height: 10),
          
          // Core In-Memory Course List Builder Pipeline
          Expanded(
            child: _fetchedCourses.isEmpty
                ? Center(
                    child: Text(
                      'No available courses found for\n${widget.studentDepartment} ($semester Semester).',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey[600], fontStyle: FontStyle.italic, height: 1.3),
                    ),
                  )
                : ListView.builder(
                    itemCount: _fetchedCourses.length,
                    physics: const BouncingScrollPhysics(),
                    itemBuilder: (context, index) {
                      final doc = _fetchedCourses[index];
                      final String docId = doc.id;
                      final course = doc.data() as Map<String, dynamic>;
                      
                      final String code = course['courseCode'] ?? 'UNK';
                      final String title = course['courseTitle'] ?? 'Untitled Course';
                      final int units = course['units'] ?? 0;

                      final bool isSelected = _selectedCourses.containsKey(docId);

                      return Card(
                        color: isSelected ? brandPillOrange.withOpacity(0.05) : Colors.white,
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isSelected ? brandPrimaryRed.withOpacity(0.4) : Colors.black12.withOpacity(0.05),
                            width: isSelected ? 1.5 : 1.0,
                          ),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          leading: Checkbox(
                            activeColor: brandPrimaryRed,
                            checkColor: Colors.white,
                            value: isSelected,
                            // 👇 Disables interactivity entirely if registration is officially locked!
                            onChanged: _isApprovedAndLocked ? null : (bool? checked) {
                              setState(() {
                                if (checked == true) {
                                  _selectedCourses[docId] = course;
                                  _totalSelectedUnits += units;
                                } else {
                                  _selectedCourses.remove(docId);
                                  _totalSelectedUnits -= units;
                                }
                              });
                            },
                          ),
                          title: Text(
                            title,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black87),
                          ),
                          subtitle: Text(
                            code,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.black54),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: brandTanBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$units Units',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.black87),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 10),
          
          // Fixed Bottom Control Hub (Calculates Limits dynamically)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  spreadRadius: 1,
                  blurRadius: 10,
                  offset: const Offset(0, -4),
                )
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded (
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Total Units Selected',
                      style: TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w500),
                    ),
                    Text(
                      '$_totalSelectedUnits Units',
                      style: TextStyle(
                        fontSize: 20, 
                        fontWeight: FontWeight.bold, 
                        color: (_totalSelectedUnits < minUnits || _totalSelectedUnits > maxUnits)
                            ? brandPrimaryRed
                            : Colors.green[700],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isApprovedAndLocked ? Colors.green[700] : brandPrimaryRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 0,
                  ),
                  // 👇 Block click action if unit bounds fail, or if it's already locked down
                  onPressed: (_totalSelectedUnits < minUnits || _totalSelectedUnits > maxUnits || _isLoadingPipeline || _isApprovedAndLocked)
                      ? null 
                      : () async {
                          setState(() {
                            _isLoadingPipeline = true;
                          });

                          final List<Map<String, dynamic>> structuredCoursesList = _selectedCourses.entries.map((entry) {
                            final String docId = entry.key;
                            final Map<String, dynamic> courseData = entry.value;

                            return {
                              'courseId': docId,
                              'courseCode': courseData['courseCode'] ?? 'UNK',
                              'courseTitle': courseData['courseTitle'] ?? 'Untitled Course',
                              'units': courseData['units'] ?? 0,
                            };
                          }).toList();

                          final bool isSuccess = await _registrationService.submitCourseRegistration(
                            studentUid: widget.studentUid,
                            academicYear: academicYear,
                            semester: semester,
                            level: widget.studentLevel,
                            department: widget.studentDepartment,
                            totalUnits: _totalSelectedUnits,
                            coursesList: structuredCoursesList,
                          );

                          if (!mounted) return;

                          setState(() {
                            _isLoadingPipeline = false;
                          });

                          if (isSuccess) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_isEditingExisting 
                                    ? 'Course registration modifications updated successfully!' 
                                    : 'Course registration submitted successfully! awaiting approval.'),
                                backgroundColor: Colors.green,
                              ),
                            );
                            Navigator.pop(context);
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Submission failed. Please check network connection.'),
                                backgroundColor: brandPrimaryRed,
                              ),
                            );
                          }
                        },
                  child: _isLoadingPipeline
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : Text(
                          _isApprovedAndLocked 
                              ? 'Approved & Locked' 
                              : (_isEditingExisting ? 'Update Registration' : 'Submit Registration'),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Safe, branded backup error layout wrapper
  Widget _buildErrorState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              )
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_clock_outlined, size: 64, color: brandPrimaryRed),
              const SizedBox(height: 16),
              const Text(
                'Access Restricted',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: brandPrimaryRed),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Colors.black54, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}