import 'package:flutter/material.dart';
import 'package:driver_app/core/theme/app_theme.dart';
import 'package:driver_app/core/data/mock_data.dart';

class PersonalInfoScreen extends StatefulWidget {
  const PersonalInfoScreen({super.key});

  @override
  State<PersonalInfoScreen> createState() => _PersonalInfoScreenState();
}

class _PersonalInfoScreenState extends State<PersonalInfoScreen> {
  late TextEditingController _nameCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _cinCtrl;
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: MockData.driverName);
    _phoneCtrl = TextEditingController(text: MockData.driverPhone);
    _emailCtrl = TextEditingController(text: 'mohammed.k@go212.ma');
    _addressCtrl = TextEditingController(text: 'Bd Zerktouni, Casablanca');
    _cinCtrl = TextEditingController(text: 'BK 123456');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _cinCtrl.dispose();
    super.dispose();
  }

  void _toggleEdit() {
    if (_isEditing) {
      // Save
      setState(() {
        MockData.driverName = _nameCtrl.text;
        MockData.driverPhone = _phoneCtrl.text;
        _isEditing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('✅ Informations mises à jour'),
          backgroundColor: AppTheme.primaryGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    } else {
      setState(() => _isEditing = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        leading: _BackBtn(onTap: () => Navigator.pop(context)),
        title: const Text('Informations personnelles',
            style: TextStyle(fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
        actions: [
          TextButton.icon(
            onPressed: _toggleEdit,
            icon: Icon(_isEditing ? Icons.check_rounded : Icons.edit_rounded, size: 18),
            label: Text(_isEditing ? 'Sauvegarder' : 'Modifier'),
            style: TextButton.styleFrom(foregroundColor: AppTheme.primaryGreen),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // ── Avatar ──
          Center(
            child: Stack(
              children: [
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: AppTheme.cardShadow,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(26),
                    child: Image.asset('assets/images/logo.png', fit: BoxFit.cover),
                  ),
                ),
                if (_isEditing)
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: AppTheme.primaryGreen,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(Icons.camera_alt_rounded, size: 14, color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 28),

          // ── Fields ──
          _InfoField(label: 'Nom complet', controller: _nameCtrl, icon: Icons.person_outline_rounded, enabled: _isEditing),
          _InfoField(label: 'Téléphone', controller: _phoneCtrl, icon: Icons.phone_outlined, enabled: _isEditing, keyboardType: TextInputType.phone),
          _InfoField(label: 'Email', controller: _emailCtrl, icon: Icons.email_outlined, enabled: _isEditing, keyboardType: TextInputType.emailAddress),
          _InfoField(label: 'Adresse', controller: _addressCtrl, icon: Icons.location_on_outlined, enabled: _isEditing),
          _InfoField(label: 'CIN', controller: _cinCtrl, icon: Icons.badge_outlined, enabled: _isEditing),
        ],
      ),
    );
  }
}

class _InfoField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final IconData icon;
  final bool enabled;
  final TextInputType? keyboardType;

  const _InfoField({
    required this.label,
    required this.controller,
    required this.icon,
    this.enabled = false,
    this.keyboardType,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: AppTheme.cardShadow,
          border: enabled ? Border.all(color: AppTheme.primaryGreen.withOpacity(0.3)) : null,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppTheme.primaryGreen.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: AppTheme.primaryGreen),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.textHint, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 4),
                  enabled
                      ? TextField(
                          controller: controller,
                          keyboardType: keyboardType,
                          style: const TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w500, color: AppTheme.textPrimary),
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                          ),
                        )
                      : Text(controller.text,
                          style: const TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w500, color: AppTheme.textPrimary)),
                ],
              ),
            ),
            if (enabled) const Icon(Icons.edit_rounded, size: 16, color: AppTheme.textHint),
          ],
        ),
      ),
    );
  }
}

class _BackBtn extends StatelessWidget {
  final VoidCallback onTap;
  const _BackBtn({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(color: AppTheme.backgroundLight, borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.arrow_back_rounded, color: AppTheme.textPrimary, size: 20),
        ),
      ),
    );
  }
}
