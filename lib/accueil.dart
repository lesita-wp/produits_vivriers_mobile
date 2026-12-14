import 'dart:async';
import 'package:flutter/material.dart';
import 'core.dart';
import 'visitor.dart';

// ---------- Vitrine flottante : produits détourés qui lévitent devant un halo ----------
// Trois produits à la fois, de tailles et d'inclinaisons différentes, flottent chacun à
// leur rythme. Toutes les 5 secondes, un nouveau groupe remplace le précédent.
class VitrineFlottante extends StatefulWidget {
  const VitrineFlottante({super.key});
  @override
  State<VitrineFlottante> createState() => _VitrineState();
}

class _VitrineState extends State<VitrineFlottante> {
  // Emplacements (fractions du cadre) : gauche, haut, taille, inclinaison de base.
  static const _places = [(0.0, 0.02, 0.40, 0.18), (0.60, 0.56, 0.38, -0.16), (0.19, 0.17, 0.62, -0.06)];
  static const _rythmes = [Duration(milliseconds: 3200), Duration(milliseconds: 3900), Duration(milliseconds: 4600)];

  List<Map<String, dynamic>> _produits = [];
  int _groupe = 0;
  Timer? _minuteur;

  @override
  void initState() {
    super.initState();
    Api.i
        .get('/produits', {'tri': 'recent'})
        .then((r) {
          final ps = L(M(r)['data']).where((p) => p['photo_modele_url'] != null).toList();
          if (!mounted || ps.isEmpty) return;
          setState(() => _produits = ps);
          if (ps.length > _places.length) {
            _minuteur = Timer.periodic(const Duration(seconds: 5), (_) {
              if (mounted) setState(() => _groupe++);
            });
          }
        })
        .catchError((_) {});
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    super.dispose();
  }

  List<Map<String, dynamic>> get _groupeCourant {
    final n = _produits.length, k = _places.length;
    if (n <= k) return _produits;
    final debut = (_groupe * k) % n;
    return [for (var i = 0; i < k; i++) _produits[(debut + i) % n]];
  }

  @override
  Widget build(BuildContext c) {
    if (_produits.isEmpty) return const SizedBox.shrink();
    final groupe = _groupeCourant;
    return LayoutBuilder(
      builder: (_, box) {
        final cote = box.biggest.shortestSide;
        return Center(
          child: SizedBox.square(
            dimension: cote,
            child: Stack(
              children: [
                // Halo lumineux derrière les produits
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          const Color(0xFFFFF3C4).withValues(alpha: .95),
                          const Color(0xFFFFD54F).withValues(alpha: .45),
                          const Color(0xFFFFD54F).withValues(alpha: 0),
                        ],
                        stops: const [0, .45, 1],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 700),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (enfant, a) => FadeTransition(
                      opacity: a,
                      child: ScaleTransition(scale: Tween(begin: .8, end: 1.0).animate(a), child: enfant),
                    ),
                    child: Stack(
                      key: ValueKey(_groupe),
                      children: [
                        for (var i = 0; i < groupe.length && i < _places.length; i++)
                          Positioned(
                            left: _places[i].$1 * cote,
                            top: _places[i].$2 * cote,
                            width: _places[i].$3 * cote,
                            height: _places[i].$3 * cote,
                            child: GestureDetector(
                              onTap: () => ouvrirProduit(c, groupe[i]),
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: Transform.rotate(
                                  angle: _places[i].$4,
                                  child: ModeleProduit(groupe[i], ombre: false, duree: _rythmes[i]),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
