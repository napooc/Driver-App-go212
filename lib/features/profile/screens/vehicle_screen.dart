import 'package:flutter/material.dart';
import 'package:driver_app/core/theme/app_theme.dart';

class VehicleScreen extends StatefulWidget {
  const VehicleScreen({super.key});
  @override
  State<VehicleScreen> createState() => _VehicleScreenState();
}

class _VehicleScreenState extends State<VehicleScreen> {
  bool _isEditing = false;
  final _brandCtrl = TextEditingController(text: 'Honda');
  final _modelCtrl = TextEditingController(text: 'PCX 125');
  final _yearCtrl = TextEditingController(text: '2023');
  final _plateCtrl = TextEditingController(text: '12345-A-67');
  final _colorCtrl = TextEditingController(text: 'Noir');

  @override
  void dispose() {
    _brandCtrl.dispose(); _modelCtrl.dispose(); _yearCtrl.dispose();
    _plateCtrl.dispose(); _colorCtrl.dispose(); super.dispose();
  }

  void _toggleEdit() {
    if (_isEditing) {
      setState(() => _isEditing = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('✅ Véhicule mis à jour'), backgroundColor: AppTheme.primaryGreen,
        behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    } else {
      setState(() => _isEditing = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
        title: const Text('Mon véhicule', style: TextStyle(fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
        actions: [
          TextButton.icon(onPressed: _toggleEdit,
            icon: Icon(_isEditing ? Icons.check_rounded : Icons.edit_rounded, size: 18),
            label: Text(_isEditing ? 'Sauvegarder' : 'Modifier'),
            style: TextButton.styleFrom(foregroundColor: AppTheme.primaryGreen)),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Container(
          width: double.infinity, padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF00C16A), Color(0xFF009B52)]),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(children: [
            const Icon(Icons.two_wheeler_rounded, size: 56, color: Colors.white),
            const SizedBox(height: 12),
            Text('${_brandCtrl.text} ${_modelCtrl.text}',
                style: const TextStyle(fontFamily: 'Inter', fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(10)),
              child: Text(_plateCtrl.text, style: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white, letterSpacing: 2)),
            ),
          ]),
        ),
        const SizedBox(height: 24),
        _VF(label: 'Marque', ctrl: _brandCtrl, icon: Icons.directions_car_rounded, on: _isEditing),
        _VF(label: 'Modèle', ctrl: _modelCtrl, icon: Icons.category_rounded, on: _isEditing),
        _VF(label: 'Année', ctrl: _yearCtrl, icon: Icons.calendar_today_rounded, on: _isEditing),
        _VF(label: 'Immatriculation', ctrl: _plateCtrl, icon: Icons.confirmation_number_rounded, on: _isEditing),
        _VF(label: 'Couleur', ctrl: _colorCtrl, icon: Icons.palette_rounded, on: _isEditing),
      ]),
    );
  }
}

class _VF extends StatelessWidget {
  final String label; final TextEditingController ctrl; final IconData icon; final bool on;
  const _VF({required this.label, required this.ctrl, required this.icon, required this.on});
  @override
  Widget build(BuildContext context) {
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: AppTheme.cardShadow),
      child: Row(children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: AppTheme.primaryGreen.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 18, color: AppTheme.primaryGreen)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.textHint)),
          const SizedBox(height: 3),
          on ? TextField(controller: ctrl, style: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500),
                decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.zero, border: InputBorder.none))
             : Text(ctrl.text, style: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500, color: AppTheme.textPrimary)),
        ])),
      ]),
    ));
  }
}
