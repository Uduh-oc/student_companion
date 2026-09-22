import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:student_companion/services/database_service.dart';
import 'package:student_companion/utils/app_alert.dart';
import 'dashboard_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _identifierController = TextEditingController();
  final TextEditingController _deptController = TextEditingController();
  final FocusNode _identifierFocusNode = FocusNode();

  String? _selectedDepartment;
  String? _selectedLevel;
  String? _liveYearErrorMessage;
  bool _isSaving = false;
  bool _identifierTouched = false;
  bool _showDeptSuggestions = false;

  // 🚨 Emergency override for 100L students onboarding late during exam windows
  bool _forceMatricFor100L = false;

  final List<String> _departments = [
    'Biochemistry',
    'Biotechnology',
    'Computer Science',
    'Cyber Security',
    'Forensic Science',
    'Industrial Chemistry',
    'Mathematics',
    'Microbiology',
    'Physics with Electronics',
    'Science Laboratory Technology',
    'Software Engineering',
    'Statistics',
    'Food Science and Technology',
    'Public Health',
    'Agricultural Engineering',
    'Biomedical Engineering',
    'Chemical Engineering',
    'Civil Engineering',
    'Computer Engineering',
    'Electrical and Electronics Engineering',
    'Industrial and Production Engineering',
    'Mechanical Engineering',
    'Mechatronics Engineering',
    'Petroleum Engineering',
    'Architecture',
    'Building',
    'Estate Management',
    'Quantity Surveying',
    'Surveying and Geoinformatics',
    'Urban and Regional Planning',
    'Nursing Science',
    'Medical Laboratory Science',
  ];

  @override
  void initState() {
    super.initState();

    _identifierFocusNode.addListener(() {
      if (!_identifierFocusNode.hasFocus) {
        setState(() {
          _identifierTouched = true;
        });
      }
    });

    _identifierController.addListener(_onFormFieldsChanged);
    _deptController.addListener(_onFormFieldsChanged);
  }

  void _onFormFieldsChanged() {
    if (mounted) {
      String currentInput = _identifierController.text;

      // 🔠 Hard-enforce text transformation to UPPERCASE in memory (handles copy/paste bugs)
      if (currentInput != currentInput.toUpperCase()) {
        currentInput = currentInput.toUpperCase();
        final int currentSelection = _identifierController.selection.baseOffset;

        _identifierController.value = _identifierController.value.copyWith(
          text: currentInput,
          selection: TextSelection.collapsed(offset: currentSelection),
        );
      }

      final String cleanInput = currentInput.trim();

      // Only auto-evaluate when they have typed at least the 4-digit JAMB year block
      if (_selectedLevel == '100 Level' &&
          !_forceMatricFor100L &&
          cleanInput.length >= 4) {
        final int? jambYear = int.tryParse(cleanInput.substring(0, 4));

        if (jambYear != null) {
          DateTime now = DateTime.now();
          int allowedStartYear = (now.month >= 1 && now.month <= 3)
              ? now.year - 1
              : now.year;

          // If they finished typing or pasted an out-of-bounds year
          if (jambYear < allowedStartYear - 1 || jambYear > now.year) {
            setState(() {
              _liveYearErrorMessage =
                  'Incorrect JAMB Year ($jambYear). This app is configured for the active entry cycle ($allowedStartYear).';
            });
          } else {
            setState(() {
              _liveYearErrorMessage = null; // Year is valid!
            });
          }
        }
      } else {
        // Clear live error trackers safely if conditions are altered
        if (_liveYearErrorMessage != null) {
          setState(() {
            _liveYearErrorMessage = null;
          });
        }
      }

      setState(() {});
    }
  }

  List<String> _getAvailableLevels() {
    final List<String> standardFourYears = [
      '100 Level',
      '200 Level',
      '300 Level',
      '400 Level',
    ];
    final List<String> fiveYears = [...standardFourYears, '500 Level'];

    if (_selectedDepartment == null) return standardFourYears;
    if (_selectedDepartment == 'Software Engineering') return standardFourYears;
    if (_selectedDepartment == 'Computer Engineering') return fiveYears;
    if (_selectedDepartment == 'Architecture') return fiveYears;
    if (_selectedDepartment == 'Building') return fiveYears;
    if (_selectedDepartment == 'Estate management') return fiveYears;
    if (_selectedDepartment == 'Quantity Surveying') return fiveYears;
    if (_selectedDepartment == 'Surveying and Geoinformatics') return fiveYears;
    if (_selectedDepartment == 'Urban and Regional Planning') return fiveYears;
    if (_selectedDepartment == 'Nursing Science') return fiveYears;
    if (_selectedDepartment == 'Medical Laboratory Science') return fiveYears;
    if (_selectedDepartment!.contains('Engineering')) return fiveYears;
    return standardFourYears;
  }

  // 🛠️ UPGRADED DYNAMIC VALIDATOR
  String? _validateIdentifier(String? value) {
    if (value == null || value.trim().isEmpty) {
      return (_selectedLevel == '100 Level' && !_forceMatricFor100L)
          ? 'Please enter your JAMB Registration Number'
          : 'Please enter your Matric Number';
    }

    final cleanValue = value.trim().toUpperCase();

    // Condition A: 100L Freshman JAMB Rules (Unless Override is True)
    if (_selectedLevel == '100 Level' && !_forceMatricFor100L) {
      final RegExp jambRegex = RegExp(r'^[0-9]{4}[0-9]{8}[A-Z]{2}$');
      if (!jambRegex.hasMatch(cleanValue)) {
        return 'Format must be YYYY + 8 digits + 2 letters\nExample: 202512345678AB';
      }

      // Double-check block to back up the live controller evaluations on submission pass
      int jambYear = int.parse(cleanValue.substring(0, 4));
      DateTime now = DateTime.now();
      int allowedStartYear = (now.month >= 1 && now.month <= 3)
          ? now.year - 1
          : now.year;

      if (jambYear < allowedStartYear - 1 || jambYear > now.year) {
        return 'Incorrect JAMB Year ($jambYear).';
      }
      return null;
    }

    // Condition B: Standard Tech-U Matriculation Structure (YY/G/XXXX)
    final int fullCurrentYear = DateTime.now().year;
    final int currentYearCeiling = fullCurrentYear % 100;
    final RegExp matricRegex = RegExp(r'^(\d{2})\/([12])\/(\d{4})$');

    if (!matricRegex.hasMatch(cleanValue)) {
      return 'Incomplete format. Use YY/G/XXXX';
    }

    final parts = cleanValue.split('/');
    final int? inputYear = int.tryParse(parts[0]);
    final String genderFlag = parts[1];

    if (inputYear == null || inputYear < 20 || inputYear > currentYearCeiling) {
      return 'Invalid academic entry year (20-$currentYearCeiling)';
    }

    if (genderFlag != '1' && genderFlag != '2') {
      return 'Gender identifier must be 1 (M) or 2 (F)';
    }

    return null;
  }

  void _submitProfile() async {
    if (!_isFormReady || !_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final DatabaseService dbService = DatabaseService();
      final String inputVal = _identifierController.text.trim().toUpperCase();
      final bool isFreshmanJambMode =
          (_selectedLevel == '100 Level' && !_forceMatricFor100L);

      // Route uniqueness validation to the correct field tracker
      bool isTaken = isFreshmanJambMode
          ? await dbService.isJambNumberTaken(inputVal)
          : await dbService.isMatricNumberTaken(inputVal);

      if (isTaken) {
        setState(() {
          _isSaving = false;
        });
        AppAlert.showError(
          context,
          isFreshmanJambMode
              ? 'This JAMB Registration Number is already registered.'
              : 'This Matric Number is already registered to another student account.',
        );
        return;
      }

      // Pass values to updated Database Service profile blueprint
      await dbService.saveStudentProfile(
        matricNumber: isFreshmanJambMode ? 'PENDING' : inputVal,
        jambNumber: isFreshmanJambMode ? inputVal : null,
        department: _selectedDepartment!,
        level: _selectedLevel!,
      );

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const DashboardScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
      String cleanErrorMessage = e.toString();
      if (e is FirebaseException && e.message != null) {
        cleanErrorMessage = e.message!;
      }
      AppAlert.showError(context, 'Database Error: $cleanErrorMessage');
    }
  }

  @override
  void dispose() {
    _identifierController.removeListener(_onFormFieldsChanged);
    _deptController.removeListener(_onFormFieldsChanged);
    _identifierController.dispose();
    _deptController.dispose();
    _identifierFocusNode.dispose();
    super.dispose();
  }

  bool get _isFormReady {
    if (_selectedDepartment == null || _selectedLevel == null) return false;
    if (_liveYearErrorMessage != null)
      return false; // Prevent submit click actions if active live warning box is showing
    final String? validationError = _validateIdentifier(
      _identifierController.text,
    );
    if (validationError != null) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    const Color brandPrimaryRed = Color(0xFFC62828);
    const Color brandTanBg = Color(0xFFF2EFE9);
    const Color brandPillOrange = Color(0xFFF5B070);

    final Size screenSize = MediaQuery.of(context).size;
    final bool isMobile = screenSize.width < 600;

    return Scaffold(
      backgroundColor: brandTanBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Container(
              width: isMobile ? double.infinity : 420,
              padding: const EdgeInsets.all(32.0),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.9),
                borderRadius: BorderRadius.circular(28.0),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Form(
                key: _formKey,
                autovalidateMode: _identifierTouched
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Complete Profile',
                      style: TextStyle(
                        fontFamily: 'Roboto',
                        fontWeight: FontWeight.w900,
                        fontSize: 28,
                        color: brandPrimaryRed,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Select your department and current academic standing to configure your unique dashboard companion.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 32),

                    // 1️⃣ Department Search Input
                    const Text(
                      'Department',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _deptController,
                      decoration: InputDecoration(
                        hintText: 'Type to search department...',
                        filled: true,
                        fillColor: brandTanBg.withOpacity(0.5),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: Colors.black54,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _showDeptSuggestions = true;
                          _selectedDepartment = null;
                          _selectedLevel = null;
                        });
                      },
                    ),

                    if (_showDeptSuggestions && _deptController.text.isNotEmpty)
                      Material(
                        color: Colors.white,
                        elevation: 0,
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: brandTanBg, width: 1.5),
                          ),
                          constraints: const BoxConstraints(maxHeight: 200),
                          child: ListView(
                            shrinkWrap: true,
                            padding: EdgeInsets.zero,
                            children: _departments
                                .where(
                                  (dept) => dept.toLowerCase().contains(
                                    _deptController.text.toLowerCase(),
                                  ),
                                )
                                .map((String filteredDept) {
                                  return ListTile(
                                    title: Text(
                                      filteredDept,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    onTap: () {
                                      setState(() {
                                        _deptController.text = filteredDept;
                                        _selectedDepartment = filteredDept;
                                        _showDeptSuggestions = false;
                                      });
                                    },
                                  );
                                })
                                .toList(),
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),

                    // 2️⃣ Current Level Chip Selection
                    const Text(
                      'Current Level',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8.0,
                      runSpacing: 8.0,
                      children: _getAvailableLevels().map((String level) {
                        final bool isSelected = _selectedLevel == level;

                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedLevel = level;
                              _identifierController.clear();
                              _identifierTouched = false;
                              _forceMatricFor100L =
                                  false; // Reset emergency flag on click
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF222426)
                                  : brandTanBg.withOpacity(0.8),
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF43474B)
                                    : Colors.transparent,
                                width: 1,
                              ),
                            ),
                            child: Text(
                              level.replaceAll(' Level', 'L'),
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.black87,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),

                    // 3️⃣ Dynamic Adaptive Identity Input Field Block
                    if (_selectedLevel != null) ...[
                      // Dynamic Toggle Switch for Late-Arriving 100L Students
                      if (_selectedLevel == '100 Level') ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Onboarding ID',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                child : const Text(
                                  'I have a Matric No.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black54,
                                  ),
                                ),
                              ),
                                Checkbox(
                                  value: _forceMatricFor100L,
                                  activeColor: brandPrimaryRed,
                                  visualDensity: VisualDensity.compact,
                                  onChanged: (bool? val) {
                                    setState(() {
                                      _forceMatricFor100L = val ?? false;
                                      _identifierController.clear();
                                      _identifierTouched = false;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                      ] else ...[
                        Text(
                          'Matric Number',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],

                      TextFormField(
                        controller: _identifierController,
                        focusNode: _identifierFocusNode,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          hintText:
                              (_selectedLevel == '100 Level' &&
                                  !_forceMatricFor100L)
                              ? 'e.g., 202512345678AB'
                              : 'e.g., 22/1/0042',
                          prefixIcon:
                              (_selectedLevel == '100 Level' &&
                                  !_forceMatricFor100L)
                              ? null
                              : const Padding(
                                  padding: EdgeInsets.only(
                                    left: 16.0,
                                    right: 4.0,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        '125/',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          color: Colors.black87,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 0,
                            minHeight: 0,
                          ),
                          filled: true,
                          fillColor: brandTanBg.withOpacity(0.5),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: brandPrimaryRed,
                              width: 1.5,
                            ),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: brandPrimaryRed,
                              width: 2,
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                        validator: _validateIdentifier,
                      ),

                      // 📢 REAL-TIME INLINE COMMUNICATION OVERLAY CONTAINER
                      if (_liveYearErrorMessage != null) ...[
                        const SizedBox(height: 10),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: brandPrimaryRed.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: brandPrimaryRed.withOpacity(0.25),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: brandPrimaryRed,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _liveYearErrorMessage!,
                                  style: const TextStyle(
                                    color: brandPrimaryRed,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 36),

                    // Setup Submit Navigation Anchor Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: (_isSaving || !_isFormReady)
                            ? null
                            : _submitProfile,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: brandPillOrange,
                          foregroundColor: Colors.black87,
                          disabledBackgroundColor: const Color(0xFFDCDEDB),
                          disabledForegroundColor: Colors.black38,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                          elevation: 0,
                        ),
                        child: _isSaving
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    brandPrimaryRed,
                                  ),
                                ),
                              )
                            : const Text(
                                'Create My Dashboard',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
