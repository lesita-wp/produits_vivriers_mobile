import 'package:flutter/material.dart';
import 'core.dart';
import 'visitor.dart';

const _vertFonce = Color(0xFF1B5E20);
const _vert = Color(0xFF2E7D32);
const _vertClair = Color(0xFF66BB6A);
const _creme = Color(0xFFF7FAF3);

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
      backgroundColor: _creme,
      body: SingleChildScrollView(
        child: Column(children: [
          _Hero(onEntrer: onEntrer),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(height: 36),
                  const _Titre('Pourquoi acheter chez nous ?', 'Un lien direct entre les champs des provinces et votre cuisine.'),
                  const SizedBox(height: 18),
                  const _Avantages(),
                  const SizedBox(height: 40),
                  _Titre('Produits du moment', 'Fraîchement mis en ligne par nos producteurs.',
                      action: TextButton.icon(onPressed: onEntrer, icon: const Icon(Icons.arrow_forward), label: const Text('Tout voir'))),
                  const SizedBox(height: 14),
                  const _ProduitsDuMoment(),
                  const SizedBox(height: 40),
                  const _Titre('Comment ça marche ?', 'Commander prend moins de deux minutes.'),
                  const SizedBox(height: 18),
                  const _Etapes(),
                  const SizedBox(height: 40),
                  const _Rejoindre(),
                  const SizedBox(height: 32),
                ]),
              ),
            ),
          ),
          const _PiedDePage(),
        ]),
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
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_vertFonce, _vert, Color(0xFF43A047)]),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
      ),
      child: Stack(children: [
        // Feuilles décoratives
        Positioned(right: -40, top: -30, child: Icon(Icons.eco, size: 240, color: Colors.white.withValues(alpha: 0.07))),
        Positioned(left: -30, bottom: -40, child: Icon(Icons.spa, size: 180, color: Colors.white.withValues(alpha: 0.06))),
        SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Padding(
                padding: EdgeInsets.fromLTRB(24, 16, 24, large ? 64 : 44),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Barre du haut : logo + connexion
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: const Icon(Icons.eco, color: _vert, size: 22),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text('Produits Vivriers', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                    TextButton(
                      onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const LoginScreen())),
                      style: TextButton.styleFrom(foregroundColor: Colors.white),
                      child: const Text('Se connecter'),
                    ),
                  ]),
                  SizedBox(height: large ? 56 : 36),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
                    child: const Text('🌱  100 % producteurs locaux', style: TextStyle(color: Colors.white, fontSize: 13)),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Du champ\nà votre table.',
                    style: TextStyle(color: Colors.white, fontSize: large ? 52 : 38, fontWeight: FontWeight.w800, height: 1.1),
                  ),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Text(
                      'Manioc, banane plantain, feuilles, épices… achetez directement aux agriculteurs des provinces '
                      'et faites-vous livrer en ville, au juste prix.',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 16, height: 1.45),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    FilledButton.icon(
                      onPressed: onEntrer,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: _vertFonce,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      icon: const Icon(Icons.storefront),
                      label: const Text('Découvrir les produits'),
                    ),
                    OutlinedButton(
                      onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const ChoixInscriptionScreen())),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white70),
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                        textStyle: const TextStyle(fontSize: 16),
                      ),
                      child: const Text('Créer un compte'),
                    ),
                  ]),
                  const SizedBox(height: 28),
                  const Wrap(spacing: 18, runSpacing: 8, children: [
                    _Badge(Icons.phone_android, 'Airtel & Moov Money'),
                    _Badge(Icons.payments_outlined, 'Paiement à la livraison'),
                    _Badge(Icons.local_shipping_outlined, 'Suivi en temps réel'),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final String texte;
  const _Badge(this.icon, this.texte);
  @override
  Widget build(BuildContext c) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: _vertClair, size: 18),
        const SizedBox(width: 6),
        Text(texte, style: const TextStyle(color: Colors.white, fontSize: 13)),
      ]);
}

// ---------- Titre de section ----------
class _Titre extends StatelessWidget {
  final String titre, sousTitre;
  final Widget? action;
  const _Titre(this.titre, this.sousTitre, {this.action});
  @override
  Widget build(BuildContext c) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titre, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: _vertFonce)),
            const SizedBox(height: 4),
            Text(sousTitre, style: TextStyle(color: Colors.grey.shade700)),
          ]),
        ),
               ?action,
      ]);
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
  Widget build(BuildContext c) => LayoutBuilder(builder: (c, box) {
        final cols = box.maxWidth > 720 ? 3 : (box.maxWidth > 460 ? 2 : 1);
        final w = (box.maxWidth - (cols - 1) * 16) / cols;
        return Wrap(spacing: 16, runSpacing: 16, children: [
          for (final (icon, titre, texte) in items)
            SizedBox(
              width: w,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 14, offset: const Offset(0, 4))],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(14)),
                    child: Icon(icon, color: _vert, size: 28),
                  ),
                  const SizedBox(height: 14),
                  Text(titre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(texte, style: TextStyle(color: Colors.grey.shade700, height: 1.4)),
                ]),
              ),
            ),
        ]);
      });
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
            return Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                const Icon(Icons.info_outline, color: Colors.grey),
                const SizedBox(width: 10),
                Expanded(child: Text(s.hasError ? 'Impossible de charger les produits pour le moment.' : 'Aucun produit en ligne pour le moment.')),
              ]),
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
  Widget build(BuildContext c) => LayoutBuilder(builder: (c, box) {
        final ligne = box.maxWidth > 640;
        final cartes = [
          for (var i = 0; i < etapes.length; i++)
            _Etape(numero: i + 1, icon: etapes[i].$1, titre: etapes[i].$2, texte: etapes[i].$3),
        ];
        if (!ligne) {
          return Column(children: [for (final e in cartes) Padding(padding: const EdgeInsets.only(bottom: 12), child: e)]);
        }
        return IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < cartes.length; i++) ...[
              if (i > 0)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Center(child: Icon(Icons.chevron_right, color: _vertClair)),
                ),
              Expanded(child: cartes[i]),
            ],
          ]),
        );
      });
}

class _Etape extends StatelessWidget {
  final int numero;
  final IconData icon;
  final String titre, texte;
  const _Etape({required this.numero, required this.icon, required this.titre, required this.texte});

  @override
  Widget build(BuildContext c) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.green.shade100),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: _vert,
            child: Text('$numero', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, size: 18, color: _vert),
                const SizedBox(width: 6),
                Text(titre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ]),
              const SizedBox(height: 6),
              Text(texte, style: TextStyle(color: Colors.grey.shade700, height: 1.4)),
            ]),
          ),
        ]),
      );
}

// ---------- Appel aux producteurs et livreurs ----------
class _Rejoindre extends StatelessWidget {
  const _Rejoindre();
  @override
  Widget build(BuildContext c) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3E0),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFFFE0B2)),
        ),
        child: Wrap(
          spacing: 20,
          runSpacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Vous êtes producteur ou livreur ?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFFE65100))),
                SizedBox(height: 6),
                Text(
                  'Vendez vos récoltes en ville sans intermédiaire, ou gagnez de l’argent en livrant les commandes près de chez vous.',
                  style: TextStyle(height: 1.4),
                ),
              ]),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const ChoixInscriptionScreen())),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFEF6C00),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
              ),
              icon: const Icon(Icons.group_add_outlined),
              label: const Text('Nous rejoindre'),
            ),
          ],
        ),
      );
}

class _PiedDePage extends StatelessWidget {
  const _PiedDePage();
  @override
  Widget build(BuildContext c) => Container(
        width: double.infinity,
        color: _vertFonce,
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 20),
        child: const Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.eco, color: _vertClair, size: 18),
            SizedBox(width: 6),
            Text('Produits Vivriers', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ]),
          SizedBox(height: 6),
          Text('Des producteurs locaux aux consommateurs urbains', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
      );
}

// =====================================================================
//  CHOIX DU TYPE DE COMPTE (Client / Producteur / Livreur)
// =====================================================================
class ChoixInscriptionScreen extends StatelessWidget {
  final bool checkout;

  /// true si on arrive depuis la page de connexion (le lien « Se connecter » revient alors en arrière).
  final bool depuisConnexion;
  const ChoixInscriptionScreen({super.key, this.checkout = false, this.depuisConnexion = false});

  static const roles = [
    ('client', Icons.shopping_basket_outlined, 'Client', 'J’achète des produits frais et je me fais livrer.', Color(0xFF2E7D32)),
    ('producteur', Icons.agriculture, 'Producteur', 'Je vends mes récoltes directement en ville.', Color(0xFFEF6C00)),
    ('livreur', Icons.delivery_dining, 'Livreur', 'Je livre les commandes et je suis payé par course.', Color(0xFF1565C0)),
  ];

  @override
  Widget build(BuildContext c) => Scaffold(
        backgroundColor: _creme,
        appBar: AppBar(title: const Text('Créer un compte'), backgroundColor: _creme),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(children: [
                const Icon(Icons.eco, size: 54, color: _vert),
                const SizedBox(height: 8),
                const Text('Quel type de compte ?', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('Choisissez votre profil pour continuer l’inscription.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
                const SizedBox(height: 28),
                LayoutBuilder(builder: (x, box) {
                  final compact = box.maxWidth < 520;
                  final cartes = [
                    for (final (role, icon, titre, texte, couleur) in roles)
                      _CarteRole(
                        icon: icon,
                        titre: titre,
                        texte: texte,
                        couleur: couleur,
                        compact: compact,
                        onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => RegisterScreen(role, checkout))),
                      ),
                  ];
                  // Les trois options restent alignées côte à côte, à hauteur égale.
                  return IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (var i = 0; i < cartes.length; i++) ...[
                        if (i > 0) SizedBox(width: compact ? 8 : 16),
                        Expanded(child: cartes[i]),
                      ],
                    ]),
                  );
                }),
                const SizedBox(height: 28),
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.center, children: [
                  const Text('Déjà un compte ?'),
                  TextButton(
                    onPressed: () => depuisConnexion
                        ? Navigator.pop(c)
                        : Navigator.pushReplacement(c, MaterialPageRoute(builder: (_) => LoginScreen(checkout: checkout))),
                    child: const Text('Se connecter', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      );
}

class _CarteRole extends StatelessWidget {
  final IconData icon;
  final String titre, texte;
  final Color couleur;
  final bool compact;
  final VoidCallback onTap;
  const _CarteRole({required this.icon, required this.titre, required this.texte, required this.couleur, required this.compact, required this.onTap});

  @override
  Widget build(BuildContext c) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        elevation: 1,
        shadowColor: Colors.black26,
        child: InkWell(
          onTap: onTap,
          hoverColor: couleur.withValues(alpha: 0.05),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: couleur.withValues(alpha: 0.25), width: 1.5),
            ),
            padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 18, vertical: compact ? 16 : 24),
            child: Column(children: [
              Container(
                padding: EdgeInsets.all(compact ? 12 : 18),
                decoration: BoxDecoration(color: couleur.withValues(alpha: 0.1), shape: BoxShape.circle),
                child: Icon(icon, color: couleur, size: compact ? 30 : 40),
              ),
              SizedBox(height: compact ? 10 : 14),
              Text(titre, textAlign: TextAlign.center, style: TextStyle(fontSize: compact ? 15 : 18, fontWeight: FontWeight.bold, color: couleur)),
              const SizedBox(height: 6),
              Text(texte, textAlign: TextAlign.center, style: TextStyle(fontSize: compact ? 12 : 14, color: Colors.grey.shade700, height: 1.35)),
              const Spacer(),
              SizedBox(height: compact ? 10 : 16),
              Icon(Icons.arrow_forward, color: couleur, size: compact ? 18 : 22),
            ]),
          ),
        ),
      );
}