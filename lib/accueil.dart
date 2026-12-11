import 'dart:async';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'core.dart';
import 'visitor.dart';
import 'inscription.dart';

// =====================================================================
//  PAGE D'ACCUEIL (affichée au lancement pour les visiteurs non connectés)
// =====================================================================
class AccueilScreen extends StatelessWidget {
  /// Appelé quand le visiteur veut entrer dans le catalogue.
  final VoidCallback onEntrer;
  const AccueilScreen({super.key, required this.onEntrer});

  @override
  Widget build(BuildContext c) {
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            _Hero(onEntrer: onEntrer),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 36),
                      const _Titre('Pourquoi acheter chez nous ?', 'Un lien direct entre les champs des provinces et votre cuisine.'),
                      const SizedBox(height: 18),
                      const _Avantages(),
                      const SizedBox(height: 40),
                      _Titre(
                        'Produits du moment',
                        'Fraîchement mis en ligne par nos producteurs.',
                        action: TextButton.icon(onPressed: onEntrer, icon: const Icon(Icons.arrow_forward), label: const Text('Tout voir')),
                      ),
                      const SizedBox(height: 14),
                      const _ProduitsDuMoment(),
                      const SizedBox(height: 40),
                      const _Titre('Comment ça marche ?', 'Commander prend moins de deux minutes.'),
                      const SizedBox(height: 18),
                      const _Etapes(),
                      const SizedBox(height: 40),
                      const _Rejoindre(),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),
            ),
            const _PiedDePage(),
          ],
        ),
      ),
    );
  }
}

// ---------- Bandeau principal ----------
class _Hero extends StatelessWidget {
  final VoidCallback onEntrer;
  const _Hero({required this.onEntrer});

  @override
  Widget build(BuildContext c) {
    final large = MediaQuery.sizeOf(c).width > 700;
    final texte = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('🌱  100 % producteurs locaux', style: TextStyle(fontSize: 13)),
        const SizedBox(height: 16),
        Text(
          'Du champ\nà votre table.',
          style: TextStyle(fontSize: large ? 52 : 38, fontWeight: FontWeight.w800, height: 1.1),
        ),
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: const Text(
            'Manioc, banane plantain, feuilles, épices… achetez directement aux agriculteurs des provinces '
            'et faites-vous livrer en ville, au juste prix.',
            style: TextStyle(fontSize: 16, height: 1.45),
          ),
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: onEntrer,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              icon: const Icon(Icons.storefront),
              label: const Text('Découvrir les produits'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const InscriptionScreen())),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18), textStyle: const TextStyle(fontSize: 16)),
              child: const Text('Créer un compte'),
            ),
          ],
        ),
        const SizedBox(height: 28),
        const Wrap(
          spacing: 18,
          runSpacing: 8,
          children: [
            _Badge(Icons.phone_android, 'Airtel & Moov Money'),
            _Badge(Icons.payments_outlined, 'Paiement à la livraison'),
            _Badge(Icons.local_shipping_outlined, 'Suivi en temps réel'),
          ],
        ),
      ],
    );
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 16, 24, large ? 48 : 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Barre du haut : logo + connexion
                Row(
                  children: [
                    const Icon(Icons.eco, size: 26),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text('Produits Vivriers', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                    TextButton(
                      onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const LoginScreen())),
                      child: const Text('Se connecter'),
                    ),
                  ],
                ),
                SizedBox(height: large ? 40 : 20),
                if (large)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: texte),
                      const SizedBox(width: 24),
                      const SizedBox(width: 420, child: _VideoAccueil()),
                    ],
                  )
                else ...[
                  const _VideoAccueil(),
                  const SizedBox(height: 12),
                  texte,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------- Vidéo de fruits du bandeau (lue en boucle, sans le son) ----------
// Le fichier est servi par l'API : storage/app/public/produits/video fruits.mp4
class _VideoAccueil extends StatefulWidget {
  const _VideoAccueil();
  @override
  State<_VideoAccueil> createState() => _VideoAccueilState();
}

class _VideoAccueilState extends State<_VideoAccueil> {
  static final _url = Uri.parse('$baseUrl/media/produits/${Uri.encodeComponent('video fruits.mp4')}');
  late final VideoPlayerController _video = VideoPlayerController.networkUrl(_url);
  bool _erreur = false;

  @override
  void initState() {
    super.initState();
    // Muet obligatoire : les navigateurs bloquent la lecture automatique d'une vidéo avec son.
    _video.setVolume(0);
    _video.setLooping(true);
    _video.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      _video.play();
    }).catchError((_) {
      if (mounted) setState(() => _erreur = true);
    });
  }

  @override
  void dispose() {
    _video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final pret = _video.value.isInitialized;
    final ratio = pret ? _video.value.aspectRatio : 16 / 9;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: AspectRatio(
        aspectRatio: ratio,
        child: _erreur
            // Pas de vidéo (API injoignable) : on garde la vitrine de produits.
            ? const VitrineFlottante()
            : pret
                ? VideoPlayer(_video)
                : const ColoredBox(
                    color: Color(0xFFFFF3C4),
                    child: Center(child: CircularProgressIndicator()),
                  ),
      ),
    );
  }
}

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

class _Badge extends StatelessWidget {
  final IconData icon;
  final String texte;
  const _Badge(this.icon, this.texte);
  @override
  Widget build(BuildContext c) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18),
      const SizedBox(width: 6),
      Text(texte, style: const TextStyle(fontSize: 13)),
    ],
  );
}

// ---------- Titre de section ----------
class _Titre extends StatelessWidget {
  final String titre, sousTitre;
  final Widget? action;
  const _Titre(this.titre, this.sousTitre, {this.action});
  @override
  Widget build(BuildContext c) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titre, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(sousTitre),
          ],
        ),
      ),
      ?action,
    ],
  );
}

// ---------- Avantages ----------
class _Avantages extends StatelessWidget {
  const _Avantages();
  static const items = [
    (Icons.agriculture, 'Fraîcheur garantie', 'Récoltés dans les provinces et envoyés directement, sans intermédiaire.'),
    (Icons.handshake_outlined, 'Prix justes', 'Le producteur fixe son prix et reçoit la plus grande part de la vente.'),
    (Icons.verified_outlined, 'Producteurs vérifiés', 'Chaque producteur et chaque produit est contrôlé avant sa mise en ligne.'),
  ];

  @override
  Widget build(BuildContext c) => LayoutBuilder(
    builder: (c, box) {
      final cols = box.maxWidth > 720 ? 3 : (box.maxWidth > 460 ? 2 : 1);
      final w = (box.maxWidth - (cols - 1) * 16) / cols;
      return Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          for (final (icon, titre, texte) in items)
            SizedBox(
              width: w,
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 28),
                      const SizedBox(height: 14),
                      Text(titre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Text(texte, style: const TextStyle(height: 1.4)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

// ---------- Produits du moment (chargés depuis l'API) ----------
class _ProduitsDuMoment extends StatefulWidget {
  const _ProduitsDuMoment();
  @override
  State<_ProduitsDuMoment> createState() => _PDMState();
}

class _PDMState extends State<_ProduitsDuMoment> {
  late final Future<List<Map<String, dynamic>>> f = Api.i.get('/produits', {'tri': 'recent'}).then((r) => L(M(r)['data']).take(8).toList());

  @override
  Widget build(BuildContext c) => FutureBuilder<List<Map<String, dynamic>>>(
    future: f,
    builder: (c, s) {
      if (s.connectionState != ConnectionState.done) {
        return const SizedBox(height: 250, child: Center(child: CircularProgressIndicator()));
      }
      final ps = s.data ?? [];
      if (s.hasError || ps.isEmpty) {
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                const Icon(Icons.info_outline),
                const SizedBox(width: 10),
                Expanded(child: Text(s.hasError ? 'Impossible de charger les produits pour le moment.' : 'Aucun produit en ligne pour le moment.')),
              ],
            ),
          ),
        );
      }
      return SizedBox(
        height: 250,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: ps.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (_, i) => SizedBox(width: 180, child: ProduitCard(ps[i])),
        ),
      );
    },
  );
}

// ---------- Étapes ----------
class _Etapes extends StatelessWidget {
  const _Etapes();
  static const etapes = [
    (Icons.shopping_basket_outlined, 'Choisissez', 'Parcourez le catalogue et remplissez votre panier.'),
    (Icons.phone_android, 'Payez', 'Airtel Money, Moov Money, carte ou espèces à la livraison.'),
    (Icons.delivery_dining, 'Recevez', 'Suivez votre commande étape par étape jusqu’à votre porte.'),
  ];

  @override
  Widget build(BuildContext c) => LayoutBuilder(
    builder: (c, box) {
      final ligne = box.maxWidth > 640;
      final cartes = [for (var i = 0; i < etapes.length; i++) _Etape(numero: i + 1, icon: etapes[i].$1, titre: etapes[i].$2, texte: etapes[i].$3)];
      if (!ligne) {
        return Column(
          children: [for (final e in cartes) Padding(padding: const EdgeInsets.only(bottom: 12), child: e)],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < cartes.length; i++) ...[
              if (i > 0)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Center(child: Icon(Icons.chevron_right)),
                ),
              Expanded(child: cartes[i]),
            ],
          ],
        ),
      );
    },
  );
}

class _Etape extends StatelessWidget {
  final int numero;
  final IconData icon;
  final String titre, texte;
  const _Etape({required this.numero, required this.icon, required this.titre, required this.texte});

  @override
  Widget build(BuildContext c) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 20,
            child: Text('$numero', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 18),
                    const SizedBox(width: 6),
                    Text(titre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(texte, style: const TextStyle(height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

// ---------- Appel aux producteurs et livreurs ----------
class _Rejoindre extends StatelessWidget {
  const _Rejoindre();
  @override
  Widget build(BuildContext c) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Wrap(
        spacing: 20,
        runSpacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Vous êtes producteur ou livreur ?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                SizedBox(height: 6),
                Text(
                  'Vendez vos récoltes en ville sans intermédiaire, ou gagnez de l’argent en livrant les commandes près de chez vous.',
                  style: TextStyle(height: 1.4),
                ),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const InscriptionScreen(roleInitial: 'producteur'))),
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16)),
            icon: const Icon(Icons.group_add_outlined),
            label: const Text('Nous rejoindre'),
          ),
        ],
      ),
    ),
  );
}

class _PiedDePage extends StatelessWidget {
  const _PiedDePage();
  @override
  Widget build(BuildContext c) => const Column(
    children: [
      Divider(height: 1),
      Padding(
        padding: EdgeInsets.symmetric(vertical: 22, horizontal: 20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.eco, size: 18),
                SizedBox(width: 6),
                Text('Produits Vivriers', style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            SizedBox(height: 6),
            Text('Des producteurs locaux aux consommateurs urbains', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
          ],
        ),
      ),
    ],
  );
}
