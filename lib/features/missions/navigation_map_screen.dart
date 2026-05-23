import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/widgets/map_widget.dart';
import 'package:latlong2/latlong.dart';

class NavigationMapScreen extends StatefulWidget {
  final Mission mission;
  const NavigationMapScreen({super.key, required this.mission});

  @override
  State<NavigationMapScreen> createState() => _NavigationMapScreenState();
}

class _NavigationMapScreenState extends State<NavigationMapScreen> {
  late Mission m;
  int _instructionIndex = 0;
  
  final List<Map<String, dynamic>> _instructions = [
    {'text': 'Tournez à droite sur Bd d\'Anfa dans 350 m', 'icon': Icons.turn_right_rounded},
    {'text': 'Continuez tout droit pendant 1.2 km', 'icon': Icons.straight_rounded},
    {'text': 'Au rond-point, prenez la 2ème sortie', 'icon': Icons.looks_two_rounded},
    {'text': 'Votre destination se trouve sur la droite', 'icon': Icons.location_on_rounded},
  ];

  @override
  void initState() {
    super.initState();
    m = widget.mission;
    // Simulate navigation instruction update
    Future.delayed(const Duration(seconds: 5), _updateInstruction);
  }

  void _updateInstruction() {
    if (!mounted) return;
    setState(() {
      _instructionIndex = (_instructionIndex + 1) % _instructions.length;
    });
    Future.delayed(const Duration(seconds: 6), _updateInstruction);
  }

  @override
  Widget build(BuildContext context) {
    // Current simulated driver position along the route
    final progress = m.currentStep.stepIndex / 3.0;
    final route = CasablancaRoutes.ainDiabToMaarif;
    final idx = (progress * (route.length - 1)).floor().clamp(0, route.length - 2);
    final driverPos = route[idx];

    return Scaffold(
      body: Stack(
        children: [
          // Plein écran Map style Waze
          Positioned.fill(
            child: MapWidget(
              driverPosition: driverPos,
              destination: CasablancaRoutes.maarif,
              routePoints: CasablancaRoutes.ainDiabToMaarif,
              zoom: 15.0,
              showControls: true,
            ),
          ),

          // En-tête : Instruction de navigation style Waze (fond noir/vert très lisible)
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B), // Fond ardoise foncé premium
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 15,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      _instructions[_instructionIndex]['icon'] as IconData,
                      color: const Color(0xFF00FF66), // Vert flashy waze
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NAVIGATION EN DIRECT',
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF00FF66),
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _instructions[_instructionIndex]['text'] as String,
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Bas : Dashboard d'infos de conduite flottantes
          Positioned(
            bottom: 24,
            left: 16,
            right: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Bouton raccourci d'ouverture Map externe
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: FloatingActionButton.extended(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: const Text('Redirection vers Google Maps/Waze...'),
                            backgroundColor: AppColors.primary,
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        );
                      },
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.text,
                      elevation: 4,
                      icon: const Icon(Icons.map_rounded, color: AppColors.primary),
                      label: Text(
                        'Ouvrir Waze',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
                
                // Dashboard de navigation principal
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 20,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      // Client & Service summary
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: m.service.color.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              m.service.label,
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: m.service.color,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            m.clientName,
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24, color: AppColors.divider),
                      
                      // Navigation Info Stats
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildNavStat(
                            '${m.estimatedMinutes} min',
                            'ARRIVÉE',
                            Icons.schedule_rounded,
                            AppColors.primary,
                          ),
                          _buildNavStat(
                            '${m.distance} km',
                            'DISTANCE',
                            Icons.straighten_rounded,
                            AppColors.info,
                          ),
                          _buildNavStat(
                            '${m.price.toStringAsFixed(0)} MAD',
                            'GAIN',
                            Icons.payments_rounded,
                            AppColors.success,
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      
                      // Bottom control buttons
                      Row(
                        children: [
                          // Bouton rouge de retour/fin
                          Expanded(
                            flex: 1,
                            child: SizedBox(
                              height: 56,
                              child: ElevatedButton(
                                onPressed: () => Navigator.pop(context),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.danger.withOpacity(0.12),
                                  foregroundColor: AppColors.danger,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                child: const Icon(Icons.close_rounded, size: 24),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Bouton principal d'action pour le parcours
                          Expanded(
                            flex: 3,
                            child: SizedBox(
                              height: 56,
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.pop(context, true); // signale une action
                                },
                                icon: const Icon(Icons.navigation_rounded, color: Colors.white),
                                label: Text(
                                  'Revenir au Live Tracking',
                                  style: GoogleFonts.inter(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavStat(String value, String label, IconData icon, Color color) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 4),
            Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 9,
            fontWeight: FontWeight.w600,
            color: AppColors.textHint,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}
