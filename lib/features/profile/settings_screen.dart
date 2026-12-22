import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notifMissions = true, _notifChat = true, _notifPromo = false;
  String _lang = 'Français';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
          title: Text('Paramètres',
              style: GoogleFonts.inter(fontSize: 17, fontWeight: FontWeight.w700))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _label('Notifications'),
        _toggle(Icons.notifications_active_rounded, 'Nouvelles missions', _notifMissions,
            (v) => setState(() => _notifMissions = v)),
        _toggle(Icons.chat_rounded, 'Messages clients', _notifChat,
            (v) => setState(() => _notifChat = v)),
        _toggle(Icons.campaign_rounded, 'Promotions', _notifPromo,
            (v) => setState(() => _notifPromo = v)),
        const SizedBox(height: 16),
        _label('Apparence'),
        _infoItem(Icons.light_mode_outlined, 'Thème', 'Clair'),
        const SizedBox(height: 16),
        _label('Langue'),
        _selectItem(Icons.language_rounded, _lang, ['Français', 'العربية', 'English'],
            (v) => setState(() => _lang = v)),
        const SizedBox(height: 16),
        _label('Application'),
        _infoItem(Icons.info_outline_rounded, 'Version', '1.0.0'),
        _infoItem(Icons.storage_rounded, 'Cache', '12.4 MB',
            trailing: TextButton(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: const Text('🧹 Cache vidé'),
                  backgroundColor: AppColors.success,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))),
              child: Text('Vider',
                  style: GoogleFonts.inter(
                      fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
            )),
      ]),
    );
  }

  Widget _label(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 10, left: 4),
      child: Text(t,
          style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              letterSpacing: 0.5)));

  Widget _toggle(IconData icon, String label, bool val, ValueChanged<bool> cb) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                    color: AppColors.overlay.withValues(alpha: .03),
                    blurRadius: 12,
                    offset: const Offset(0, 4))
              ]),
          child: Row(children: [
            Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 18, color: AppColors.primary)),
            const SizedBox(width: 12),
            Expanded(
                child: Text(label,
                    style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500))),
            Switch.adaptive(value: val, onChanged: cb, activeThumbColor: AppColors.primary),
          ])));

  Widget _selectItem(IconData icon, String val, List<String> opts, ValueChanged<String> cb) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                        color: AppColors.overlay.withValues(alpha: .03),
                        blurRadius: 12,
                        offset: const Offset(0, 4))
                  ]),
              child: Row(children: [
                Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10)),
                    child: Icon(icon, size: 18, color: AppColors.primary)),
                const SizedBox(width: 12),
                Expanded(
                    child: Text('Langue',
                        style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500))),
                DropdownButton<String>(
                    value: val,
                    underline: const SizedBox(),
                    style: GoogleFonts.inter(
                        fontSize: 13, color: AppColors.primary, fontWeight: FontWeight.w600),
                    items: opts.map((o) => DropdownMenuItem(value: o, child: Text(o))).toList(),
                    onChanged: (v) {
                      if (v != null) cb(v);
                    }),
              ])));

  Widget _infoItem(IconData icon, String label, String val, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                    color: AppColors.overlay.withValues(alpha: .03),
                    blurRadius: 12,
                    offset: const Offset(0, 4))
              ]),
          child: Row(children: [
            Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 18, color: AppColors.primary)),
            const SizedBox(width: 12),
            Expanded(
                child: Text(label,
                    style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500))),
            trailing ??
                Text(val, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
          ])));
}
