import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../services/local_account_storage.dart';
import '../widgets/birthday_age_picker.dart';
import '../widgets/profile_avatar.dart';

/// Multi-step onboarding flow collecting name, profile picture, age, and terms consent.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.storage,
    required this.onAccountCreated,
  });

  final LocalAccountStorage storage;
  final void Function(LocalAccount account) onAccountCreated;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  final TextEditingController _nameController = TextEditingController();

  int _currentPage = 0;
  int _selectedAge = 20;
  bool _agreedToTerms = false;
  bool _isSaving = false;
  String? _profileImagePath;
  String? _nameError;

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickProfilePicture() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (picked == null || picked.path.isEmpty) return;
      final pickedPath = picked.path;

      // Copy to app support directory so it persists even if source is moved
      String savedPath = pickedPath;
      try {
        final appDir = await getApplicationSupportDirectory();
        final ext = pickedPath.contains('.')
            ? pickedPath.substring(pickedPath.lastIndexOf('.'))
            : '.png';
        final target = File('${appDir.path}/profile_avatar$ext');
        await File(pickedPath).copy(target.path);
        await FileImage(target).evict();
        savedPath = target.path;
      } catch (_) {}

      if (mounted) {
        setState(() => _profileImagePath = savedPath);
      }
    } catch (_) {}
  }

  void _goToNextPage() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Please enter your name');
      return;
    }
    setState(() {
      _nameError = null;
      _currentPage = 1;
    });
    _pageController.animateToPage(
      1,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _goBack() {
    setState(() => _currentPage = 0);
    _pageController.animateToPage(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _createAccount() async {
    final name = _nameController.text.trim();
    final age = _selectedAge;

    if (name.isEmpty) {
      _goBack();
      setState(() => _nameError = 'Please enter your name');
      return;
    }

    if (age < 1 || age > 120) {
      return;
    }

    if (!_agreedToTerms) return;

    setState(() {
      _isSaving = true;
    });

    final account = await widget.storage.saveAccount(
      name: name,
      age: age,
      acceptedTerms: true,
      profileImagePath: _profileImagePath,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);
    widget.onAccountCreated(account);
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          ProfileAvatar(imagePath: _profileImagePath, size: 42),
          const Spacer(),
          Row(
            children: [
              _StageIconDot(
                icon: Icons.person_rounded,
                active: _currentPage == 0,
                completed: _currentPage > 0,
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 24,
                height: 2.5,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: _currentPage > 0
                      ? const Color(0xFF1DB954)
                      : const Color(0xFF444444),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              _StageIconDot(
                icon: Icons.cake_rounded,
                active: _currentPage == 1,
                completed: false,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarPicker() {
    return Center(
      child: GestureDetector(
        key: const Key('upload_avatar_button'),
        onTap: _pickProfilePicture,
        child: Stack(
          alignment: Alignment.bottomRight,
          children: [
            ProfileAvatar(
              imagePath: _profileImagePath,
              size: 120,
              borderWidth: 2,
            ),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF212121), width: 2.5),
              ),
              child: const Icon(
                Icons.camera_alt_rounded,
                size: 18,
                color: Color(0xFF212121),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNamePage() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAvatarPicker(),
          const SizedBox(height: 10),
          Center(
            child: TextButton.icon(
              onPressed: _pickProfilePicture,
              icon: const Icon(
                Icons.upload_rounded,
                size: 16,
                color: Color(0xFFBDBDBD),
              ),
              label: Text(
                _profileImagePath == null
                    ? 'Upload profile picture'
                    : 'Change profile picture',
                style: const TextStyle(color: Color(0xFFBDBDBD), fontSize: 13),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'What should I call you?',
            style: TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Create your free, open-source local Melo profile.',
            style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 14),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _nameController,
            maxLength: 40,
            inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
            textInputAction: TextInputAction.next,
            style: const TextStyle(color: Colors.white, fontSize: 16),
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
            onSubmitted: (_) => _goToNextPage(),
            decoration: InputDecoration(
              counterText: '',
              hintText: 'Enter your name',
              hintStyle: const TextStyle(color: Color(0xFF7A7A7A)),
              errorText: _nameError,
              filled: true,
              fillColor: const Color(0xFF2E2E2E),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 18,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Colors.white, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _goToNextPage,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF212121),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Continue'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAgeAndTermsPage() {
    final name = _nameController.text.trim();
    final canSubmit = _agreedToTerms && !_isSaving;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAvatarPicker(),
          const SizedBox(height: 24),
          Text(
            name.isEmpty ? 'How old are you?' : 'Nice to meet you, $name',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Scroll Month, Day, and Year to set your age and confirm terms.',
            style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 14),
          ),
          const SizedBox(height: 16),
          BirthdayAgePicker(
            key: const Key('birthday_age_picker'),
            initialAge: _selectedAge,
            onAgeChanged: (age) => setState(() => _selectedAge = age),
          ),
          const SizedBox(height: 18),
          InkWell(
            key: const Key('terms_todo_box'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _agreedToTerms = !_agreedToTerms),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF2A2A2A),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _agreedToTerms
                      ? Colors.white
                      : const Color(0xFF3E3E3E),
                  width: 1.4,
                ),
              ),
              child: Row(
                children: [
                  Checkbox(
                    key: const Key('terms_checkbox'),
                    value: _agreedToTerms,
                    onChanged: (val) {
                      setState(() => _agreedToTerms = val ?? false);
                    },
                    activeColor: Colors.white,
                    checkColor: const Color(0xFF212121),
                    side: const BorderSide(color: Color(0xFF8A8A8A), width: 1.8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'By creating this local account, I agree to all terms and conditions',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              SizedBox(
                height: 52,
                child: OutlinedButton(
                  onPressed: _isSaving ? null : _goBack,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFF4A4A4A)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                  ),
                  child: const Text('Back'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    key: const Key('create_account_button'),
                    onPressed: canSubmit ? _createAccount : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF212121),
                      disabledBackgroundColor: const Color(0xFF3A3A3A),
                      disabledForegroundColor: const Color(0xFF7A7A7A),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Color(0xFF212121),
                            ),
                          )
                        : const Text('Create Account'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF212121),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              children: [
                _buildHeader(),
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _buildNamePage(),
                      _buildAgeAndTermsPage(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StageIconDot extends StatelessWidget {
  const _StageIconDot({
    required this.icon,
    required this.active,
    required this.completed,
  });

  final IconData icon;
  final bool active;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final bg = completed
        ? const Color(0xFF1DB954)
        : active
            ? Colors.white
            : const Color(0xFF333333);
    final fg = (completed || active) ? Colors.black : const Color(0xFF8E8E8E);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: 28,
      height: 28,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Icon(icon, size: 15, color: fg),
    );
  }
}
