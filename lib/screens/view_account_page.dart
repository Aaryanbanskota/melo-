import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../services/local_account_storage.dart';
import '../widgets/birthday_age_picker.dart';
import '../widgets/profile_avatar.dart';

/// Page for viewing and editing local account details and profile picture.
class ViewAccountPage extends StatefulWidget {
  const ViewAccountPage({
    super.key,
    required this.account,
    required this.storage,
    required this.onAccountUpdated,
  });

  final LocalAccount account;
  final LocalAccountStorage storage;
  final void Function(LocalAccount updated) onAccountUpdated;

  @override
  State<ViewAccountPage> createState() => _ViewAccountPageState();
}

class _ViewAccountPageState extends State<ViewAccountPage> {
  late final TextEditingController _nameCtrl;
  late int _selectedAge;
  String? _profileImagePath;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.account.name);
    _selectedAge = widget.account.age;
    _profileImagePath = widget.account.profileImagePath;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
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

      if (mounted) setState(() => _profileImagePath = savedPath);
    } catch (_) {}
  }

  Future<void> _saveChanges() async {
    final name = _nameCtrl.text.trim();
    final age = _selectedAge;
    if (name.isEmpty || age < 1 || age > 120) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid name and age.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    final updated = await widget.storage.saveAccount(
      name: name,
      age: age,
      acceptedTerms: true,
      profileImagePath: _profileImagePath,
    );
    if (!mounted) return;
    setState(() => _isSaving = false);
    widget.onAccountUpdated(updated);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Account updated')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF121212),
        foregroundColor: Colors.white,
        title: const Text(
          'View Account',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: GestureDetector(
                  onTap: _pickProfilePicture,
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      ProfileAvatar(
                        imagePath: _profileImagePath,
                        size: 112,
                        borderWidth: 2,
                      ),
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF121212),
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.edit_rounded,
                          size: 17,
                          color: Color(0xFF121212),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: _pickProfilePicture,
                  child: const Text(
                    'Change Profile Picture',
                    style: TextStyle(color: Color(0xFF1DB954)),
                  ),
                ),
              ),
              if (_profileImagePath != null)
                Center(
                  child: TextButton(
                    onPressed: () => setState(() => _profileImagePath = null),
                    child: const Text(
                      'Reset to Default Melo Logo',
                      style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 12),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              const Text(
                'Name',
                style: TextStyle(color: Color(0xFFBDBDBD), fontSize: 13),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _nameCtrl,
                maxLength: 40,
                inputFormatters: [
                  FilteringTextInputFormatter.singleLineFormatter,
                ],
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  counterText: '',
                  filled: true,
                  fillColor: const Color(0xFF282828),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Birthday / Age',
                style: TextStyle(color: Color(0xFFBDBDBD), fontSize: 13),
              ),
              const SizedBox(height: 8),
              BirthdayAgePicker(
                initialAge: _selectedAge,
                onAgeChanged: (age) => setState(() => _selectedAge = age),
              ),
              const SizedBox(height: 28),
              ElevatedButton(
                onPressed: _isSaving ? null : _saveChanges,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF121212),
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Save Changes',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
