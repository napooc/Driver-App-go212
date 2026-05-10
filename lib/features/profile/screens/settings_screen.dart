import 'package:flutter/material.dart';
import 'package:driver_app/core/theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notifMissions = true;
  bool _notifChat = true;
  bool _notifPromo = false;
  bool _darkMode = false;
  String _language = 'Français';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
        title: const Text('Paramètres', style: TextStyle(fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
      ),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        _SectionLabel('Notifications'),
        _ToggleItem(icon: Icons.notifications_active_rounded, label: 'Nouvelles missions', value: _notifMissions,
          onChanged: (v) => setState(() => _notifMissions = v)),
        _ToggleItem(icon: Icons.chat_rounded, label: 'Messages clients', value: _notifChat,
          onChanged: (v) => setState(() => _notifChat = v)),
        _ToggleItem(icon: Icons.campaign_rounded, label: 'Promotions', value: _notifPromo,
          onChanged: (v) => setState(() => _notifPromo = v)),

        const SizedBox(height: 16),
        _SectionLabel('Apparence'),
        _ToggleItem(icon: Icons.dark_mode_rounded, label: 'Mode sombre', value: _darkMode,
          onChanged: (v) => setState(() => _darkMode = v)),

        const SizedBox(height: 16),
        _SectionLabel('Langue'),
        _SelectItem(icon: Icons.language_rounded, label: 'Langue', value: _language,
          options: ['Français', 'العربية', 'English'],
          onChanged: (v) => setState(() => _language = v)),

        const SizedBox(height: 16),
        _SectionLabel('Application'),
        _InfoItem(icon: Icons.info_outline_rounded, label: 'Version', value: '1.0.0'),
        _InfoItem(icon: Icons.storage_rounded, label: 'Cache', value: '12.4 MB', trailing: TextButton(
          onPressed: () {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: const Text('🧹 Cache vidé'), backgroundColor: AppTheme.primaryGreen,
              behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ));
          },
          child: const Text('Vider', style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.primaryGreen)),
        )),
      ]),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);
  @override
  Widget build(BuildContext context) {
    return Padding(padding: const EdgeInsets.only(bottom: 10, left: 4),
      child: Text(text, style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textSecondary, letterSpacing: 0.5)));
  }
}

class _ToggleItem extends StatelessWidget {
  final IconData icon; final String label; final bool value; final ValueChanged<bool> onChanged;
  const _ToggleItem({required this.icon, required this.label, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: AppTheme.cardShadow),
      child: Row(children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: AppTheme.primaryGreen.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 18, color: AppTheme.primaryGreen)),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500, color: AppTheme.textPrimary))),
        Switch.adaptive(value: value, onChanged: onChanged, activeColor: AppTheme.primaryGreen),
      ]),
    ));
  }
}

class _SelectItem extends StatelessWidget {
  final IconData icon; final String label, value; final List<String> options; final ValueChanged<String> onChanged;
  const _SelectItem({required this.icon, required this.label, required this.value, required this.options, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: AppTheme.cardShadow),
      child: Row(children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: AppTheme.primaryGreen.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 18, color: AppTheme.primaryGreen)),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500, color: AppTheme.textPrimary))),
        DropdownButton<String>(
          value: value, underline: const SizedBox(),
          style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.primaryGreen, fontWeight: FontWeight.w600),
          items: options.map((o) => DropdownMenuItem(value: o, child: Text(o))).toList(),
          onChanged: (v) { if (v != null) onChanged(v); },
        ),
      ]),
    ));
  }
}

class _InfoItem extends StatelessWidget {
  final IconData icon; final String label, value; final Widget? trailing;
  const _InfoItem({required this.icon, required this.label, required this.value, this.trailing});
  @override
  Widget build(BuildContext context) {
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: AppTheme.cardShadow),
      child: Row(children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: AppTheme.primaryGreen.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 18, color: AppTheme.primaryGreen)),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500, color: AppTheme.textPrimary))),
        trailing ?? Text(value, style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.textSecondary)),
      ]),
    ));
  }
}
