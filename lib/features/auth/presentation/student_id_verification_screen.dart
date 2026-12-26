import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:image_picker/image_picker.dart';
import '../domain/student_auth_controller.dart';

/// Matches Stitch screen: `Student — Sign Up & ID Verification`.
class StudentIdVerificationScreen extends ConsumerStatefulWidget {
  const StudentIdVerificationScreen({super.key});

  @override
  ConsumerState<StudentIdVerificationScreen> createState() =>
      _StudentIdVerificationScreenState();
}

class _StudentIdVerificationScreenState extends ConsumerState<StudentIdVerificationScreen> {
  static const _faculties = [
    'Computing',
    'Education',
    'Agriculture',
    'Basic Medical Sci.',
    'Science',
    'Arts & Social Sci.',
  ];

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _idNumberController = TextEditingController();

  String _selectedFaculty = _faculties.first;
  String _idType = 'FUD_REG';
  Uint8List? _evidenceBytes;
  String? _evidenceFileName;
  String? _localValidationError;

  @override
  void initState() {
    super.initState();
    final user = ref.read(studentAuthProvider).user;
    if (user?.fullName != null) _nameController.text = user!.fullName!;
    if (user?.phone != null) _phoneController.text = user!.phone!;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _idNumberController.dispose();
    super.dispose();
  }

  Future<void> _pickEvidence() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    setState(() {
      _evidenceBytes = bytes;
      _evidenceFileName = picked.name;
      _localValidationError = null;
    });
  }

  void _submit() {
    if (_nameController.text.trim().length < 2 ||
        _phoneController.text.trim().length < 10 ||
        _idNumberController.text.trim().length < 6) {
      setState(() => _localValidationError = 'Complete your full name, phone number, and ID.');
      return;
    }
    if (_idType == 'NIN' && !RegExp(r'^\d{11}$').hasMatch(_idNumberController.text.trim())) {
      setState(() => _localValidationError = 'NIN must be exactly 11 digits.');
      return;
    }
    if (_evidenceBytes == null) {
      setState(
        () => _localValidationError = 'Upload a clear photo of your Student ID or NIN slip.',
      );
      return;
    }

    setState(() => _localValidationError = null);
    ref.read(studentAuthProvider.notifier).submitVerification(
          fullName: _nameController.text.trim(),
          phone: _phoneController.text.trim(),
          faculty: _selectedFaculty,
          idType: _idType,
          idNumber: _idNumberController.text.trim(),
          evidenceBytes: _evidenceBytes!,
          evidenceFileName: _evidenceFileName ?? 'id_evidence.jpg',
        );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(studentAuthProvider);
    final errorText = _localValidationError ?? auth.errorMessage;

    return Scaffold(
      backgroundColor: FudColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: FudColors.primary,
                          borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                        ),
                        child: const Icon(Icons.two_wheeler, color: FudColors.onPrimary, size: 20),
                      ),
                      const SizedBox(width: 8),
                      Text('FUD BIKE', style: FudTypography.labelLg()),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const FudStatusBadge(label: 'Student Sign Up', tone: FudBadgeTone.primary),
                      const SizedBox(width: 4),
                      TextButton.icon(
                        onPressed: auth.isSubmitting
                            ? null
                            : () => ref.read(studentAuthProvider.notifier).logout(),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.logout, size: 15, color: FudColors.danger),
                        label: Text(
                          'Sign Out',
                          style: FudTypography.labelSm(color: FudColors.danger),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Verify Student ID', style: FudTypography.headlineMd()),
              const SizedBox(height: 4),
              Text(
                'Verify your identity once to ride safely across Federal University Dutse.',
                style: FudTypography.bodySm(),
              ),
              const SizedBox(height: 16),

              if (errorText != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: FudColors.dangerContainer,
                    borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                    border: Border.all(color: FudColors.danger),
                  ),
                  child: Text(
                    errorText,
                    style: FudTypography.bodySm(color: FudColors.onDangerContainer),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Student Details Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Full Name', style: FudTypography.labelMd()),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _nameController,
                        decoration: const InputDecoration(hintText: 'Yusuf Musa'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Phone Number', style: FudTypography.labelMd()),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: _phoneController,
                                  keyboardType: TextInputType.phone,
                                  decoration: const InputDecoration(hintText: '09018710083'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Faculty', style: FudTypography.labelMd()),
                                const SizedBox(height: 6),
                                DropdownButtonFormField<String>(
                                  initialValue: _selectedFaculty,
                                  isExpanded: true,
                                  items: _faculties
                                      .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) setState(() => _selectedFaculty = v);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // ID Verification Card (FUD Reg Number vs NIN + Picture Support Evidence)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('ID Verification', style: FudTypography.titleMd()),
                          const FudStatusBadge(
                            label: 'Required',
                            tone: FudBadgeTone.primary,
                            icon: Icons.verified_user,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: FudColors.background,
                          borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                          border: Border.all(color: FudColors.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _IdToggleButton(
                                label: 'FUD Reg Number',
                                selected: _idType == 'FUD_REG',
                                onTap: () => setState(() => _idType = 'FUD_REG'),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _IdToggleButton(
                                label: 'NIN',
                                selected: _idType == 'NIN',
                                onTap: () => setState(() => _idType = 'NIN'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _idType == 'FUD_REG' ? 'FUD Reg Number' : '11-Digit NIN',
                        style: FudTypography.labelMd(),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _idNumberController,
                        keyboardType:
                            _idType == 'NIN' ? TextInputType.number : TextInputType.text,
                        decoration: InputDecoration(
                          hintText: _idType == 'FUD_REG' ? 'e.g. FUD/SCI/22/1045' : '11-digit NIN',
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text('Picture Support Evidence', style: FudTypography.labelMd()),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: _pickEvidence,
                        borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: FudColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                            border: Border.all(color: FudColors.primary),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: FudColors.primary,
                                  borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                                ),
                                child: const Icon(
                                  Icons.add_a_photo,
                                  color: FudColors.onPrimary,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _evidenceFileName ?? 'Upload Student ID or NIN Slip',
                                      style: FudTypography.labelMd(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      _evidenceBytes != null
                                          ? 'Photo attached — tap to change'
                                          : 'Clear front photo (JPG or PNG, max 5MB)',
                                      style: FudTypography.bodySm(),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              FudPrimaryButton(
                label: 'Verify & Create Account',
                isLoading: auth.isSubmitting,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IdToggleButton extends StatelessWidget {
  const _IdToggleButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? FudColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(FudTheme.radiusSm),
        ),
        child: Text(
          label,
          style: FudTypography.labelSm(
            color: selected ? FudColors.onPrimary : FudColors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
