import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'core.dart';
import 'echanges.dart';
import 'inscription.dart';
import 'suivi.dart';
import 'accueil.dart' show VitrineFlottante;

// ---------- Favoris ----------


class VisiteurHome extends StatelessWidget {
  const VisiteurHome({super.key});
  @override
  Widget build(BuildContext c) {
    return Shell([
      ('Accueil', Icons.home_rounded, const CatalogueTab()),
      ('Favoris', Icons.favorite_border, const FavorisScreen()),
      ('Commandes', Icons.receipt_long_outlined, const MesCommandes()),
      ('Profil', Icons.account_circle_outlined, const CompteTab()),
    ]);
  }
}

class NeedLogin extends StatelessWidget {
  final String msg;
  const NeedLogin(this.msg, {super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(leading: backBtn(c), title: const Text('Mon espace')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.lock_outline, size: 48),
              const SizedBox(height: 8),
              Text(msg, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const LoginScreen())), child: const Text('Se connecter / Créer un compte')),
            ]),
          ),
        ),
      );
}

class CompteTab extends StatelessWidget {
  const CompteTab({super.key});
  @override
  Widget build(BuildContext c) =>
      c.watch<Auth>().user == null ? const NeedLogin('Sans compte, vous pouvez voir tous les produits et toutes les boutiques. Connectez-vous ou créez un compte pour commander.') : const ProfilTab();
}

// ---------- Catalogue ----------
class CatalogueTab extends StatefulWidget {
  const CatalogueTab({super.key});
  @override
  State<CatalogueTab> createState() => _CatState();
}

class _CatState extends State<CatalogueTab> {
  final q = TextEditingController();
  final pmin = TextEditingController(), pmax = TextEditingController();
  List<Map<String, dynamic>> items = [], cats = [];
  int page = 1, last = 1;
  bool loading = false;
  String? err, cat;
  String tri = 'recent';
  /// Produits détourés montrés dans la bannière verte (choisis au premier chargement).
  List<Map<String, dynamic>> vedettes = [];

  @override
  void initState() {
    super.initState();
    // Catégories : affichées tout de suite si déjà connues, puis rafraîchies.
    final cleCats = CacheApi.cle('/categories');
    cats = L(CacheApi.immediat(cleCats)?['data']);
    CacheApi.lire(cleCats).then((m) {
      if (m != null && mounted && cats.isEmpty) setState(() => cats = L(m['data']));
    });
    Api.i.get('/categories').then((r) {
      CacheApi.ecrire(cleCats, {'data': r['data']});
      if (mounted) setState(() => cats = L(r['data']));
    }).catchError((_) {});
    load(true);
  }

  /// Numéro de la dernière demande : une réponse arrivée trop tard (filtre changé entre-temps) est ignorée.
  int _demande = 0;

  Future<void> load([bool reset = false]) async {
    if (reset) {
      page = 1;
      if (context.read<Auth>().role == 'client') context.read<Favs>().load();
    }
    final params = <String, dynamic>{
      'q': q.text.trim(), 'categorie_id': cat, 'tri': tri,
      'prix_min': pmin.text.trim(), 'prix_max': pmax.text.trim(), 'page': page,
    };
    final cle = CacheApi.cle('/produits', params);
    final numero = ++_demande;

    // 1. Ce qu'on connaît déjà s'affiche tout de suite (aucune attente).
    if (reset) {
      final connu = CacheApi.immediat(cle) ?? await CacheApi.lire(cle);
      if (!mounted || numero != _demande) return;
      setState(() {
        items = connu == null ? [] : L(connu['data']);
        last = connu == null ? 1 : n(connu['last_page']).toInt();
        _vedettes();
      });
    }
    // Le rond de chargement n'apparaît que s'il n'y a encore rien à montrer.
    setState(() {
      loading = true;
      err = null;
    });

    // 2. On demande la version à jour au serveur, sans bloquer l'écran.
    try {
      final r = await Api.i.get('/produits', params);
      if (!mounted || numero != _demande) return;
      final frais = L(r['data']);
      // On n'enregistre sur le téléphone que les listes sans recherche texte (elles reviennent souvent).
      CacheApi.ecrire(cle, {'data': r['data'], 'last_page': r['last_page']}, disque: q.text.trim().isEmpty);
      setState(() {
        if (page == 1) {
          items = frais;
        } else {
          items.addAll(frais);
        }
        last = n(r['last_page']).toInt();
        _vedettes();
      });
    } on ApiError catch (e) {
      // Pas de réseau mais des produits déjà affichés : on les garde sans message d'erreur.
      if (mounted && numero == _demande && items.isEmpty) setState(() => err = e.message);
    } finally {
      if (mounted && numero == _demande) setState(() => loading = false);
    }
  }

  /// Une pastille par catégorie, précédée de « Tous ».
  List<Widget> _pastilles({VoidCallback? apres}) => [
        _PastilleCategorie(nom: 'Tous', image: null, choisi: cat == null, onTap: () { cat = null; load(true); apres?.call(); }),
        for (final k in cats)
          _PastilleCategorie(
            nom: '${k['libelle']}',
            image: imageCategorie('${k['libelle']}'),
            choisi: cat == '${k['id']}',
            onTap: () { cat = '${k['id']}'; load(true); apres?.call(); },
          ),
      ];

  /// « Voir tout » : toutes les catégories d'un coup d'œil.
  void _vedettes() {
    if (vedettes.isEmpty) vedettes = items.where((p) => p['photo_modele_url'] != null).take(3).toList();
  }

  Future<void> filtrer() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => AlertDialog(
        title: const Text('Filtrer par prix'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: pmin, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Prix minimum (FCFA)')),
          TextField(controller: pmax, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Prix maximum (FCFA)')),
        ]),
        actions: [
          TextButton(onPressed: () { pmin.clear(); pmax.clear(); Navigator.pop(x, true); }, child: const Text('Effacer')),
          FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Appliquer')),
        ],
      ),
    );
    if (ok == true) load(true);
  }

  @override
  Widget build(BuildContext c) {
    final auth = c.watch<Auth>();
    final nomCat = cat == null ? null : '${cats.firstWhere((k) => '${k['id']}' == cat, orElse: () => <String, dynamic>{})['libelle'] ?? ''}';
    final haut = MediaQuery.paddingOf(c).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
      body: RefreshIndicator(
          onRefresh: () => load(true),
          child: CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: Stack(children: [
                // Bandeau vert de l'identité, arrondi en bas
                Container(
                  height: haut + 150,
                  decoration: const BoxDecoration(
                    gradient: kDegrade,
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(20, haut + 14, 20, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _EnTete(connecte: auth.user != null),
                    const SizedBox(height: 18),
                    const _CartePromo(),
                    const SizedBox(height: 22),
                  ]),
                ),
              ]),
            ),
            // Barre de recherche, juste au-dessus des catégories
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                child: _BarreRecherche(
                  ctrl: q,
                  onRecherche: () => load(true),
                  onFiltre: filtrer,
                  onTri: (v) { tri = v; load(true); },
                ),
              ),
            ),
            // Catégories : titre + « Voir tout », puis pastilles (image ronde à gauche, nom à droite)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                child: Row(children: [
                  const Expanded(child: Text('Catégories', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 56,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [for (final p in _pastilles()) Padding(padding: const EdgeInsets.only(right: 10), child: p)],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: const _Banniere(),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 12, 6),
                child: Row(children: [
                  Expanded(
                    child: Text(nomCat ?? 'Produits du moment', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const TousLesProduits())),
                    child: const Text('Voir tout'),
                  ),
                ]),
              ),
            ),
            if (err != null && items.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: ErrV(err!, () => load(true)))
            else if (items.isEmpty && loading)
              const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
            else if (items.isEmpty)
              const SliverFillRemaining(hasScrollBody: false, child: Empty('Aucun produit trouvé'))
            else ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 220,
                    childAspectRatio: .66,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 18,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _Apparition(index: i, child: ProduitCard(items[i])),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          ]),
        ),
      ),
    );
  }
}

// ---------- En-tête : titre centré, puis panier et cloche ----------
class _EnTete extends StatelessWidget {
  final bool connecte;
  const _EnTete({required this.connecte});

  @override
  Widget build(BuildContext c) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        // Logo de l'application
        const LogoVGO(taille: 46, surVert: true),
        const SizedBox(width: 10),
        Expanded(
          child: Column(children: [
            const Text(
              'VOS PRODUITS FRAIS\nDIRECTEMENT À VOTRE TABLE',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800, height: 1.25, letterSpacing: .4),
            ),
            const SizedBox(height: 8),
            // Petit ruban aux couleurs du Gabon (vert, jaune, bleu)
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: const SizedBox(
                width: 72,
                height: 5,
                child: Row(children: [
                  Expanded(child: ColoredBox(color: Color(0xFF009E60))),
                  Expanded(child: ColoredBox(color: kAccent)),
                  Expanded(child: ColoredBox(color: Color(0xFF3A75C4))),
                ]),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 10),
        // Le panier au-dessus de la cloche des notifications
        Column(mainAxisSize: MainAxisSize.min, children: [
          const _BoutonPanier(),
          const SizedBox(height: 8),
          _BoutonRond(
            icon: Icons.notifications_none,
            taille: 44,
            pastille: connecte,
            onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
          ),
        ]),
      ]);
}

/// Panier en haut de l'accueil, avec le nombre d'articles.
class _BoutonPanier extends StatelessWidget {
  const _BoutonPanier();
  @override
  Widget build(BuildContext c) {
    final nb = c.watch<Cart>().count;
    return Badge(
      isLabelVisible: nb > 0,
      label: Text('$nb'),
      offset: const Offset(-4, 4),
      child: _BoutonRond(icon: Icons.shopping_cart_outlined, taille: 44, onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const PanierTab()))),
    );
  }
}

/// Bouton rond blanc bordé (cloche, retour, favori…).
class _BoutonRond extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool pastille;
  final double taille;
  const _BoutonRond({required this.icon, required this.onTap, this.pastille = false, this.taille = 52});

  @override
  Widget build(BuildContext c) => Material(
        color: Colors.white,
        elevation: 3,
        shadowColor: const Color(0x222B2A28),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: taille,
            height: taille,
            child: Stack(alignment: Alignment.center, children: [
              Icon(icon, size: taille * .44, color: kSombre),
              if (pastille)
                Positioned(
                  top: taille * .22,
                  right: taille * .24,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(color: kAccent, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
                  ),
                ),
            ]),
          ),
        ),
      );
}

// ---------- Recherche en pilule + bouton filtres ----------
class _BarreRecherche extends StatelessWidget {
  final TextEditingController ctrl;
  final VoidCallback onRecherche, onFiltre;
  final ValueChanged<String> onTri;
  const _BarreRecherche({required this.ctrl, required this.onRecherche, required this.onFiltre, required this.onTri});

  @override
  Widget build(BuildContext c) {
    const bord = OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(30)), borderSide: BorderSide(color: kBord));
    return Row(children: [
      Expanded(
        child: TextField(
          controller: ctrl,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => onRecherche(),
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            hintText: 'Que voulez-vous acheter ?',
            hintStyle: const TextStyle(color: kGris, fontSize: 15),
            prefixIcon: const Padding(padding: EdgeInsets.only(left: 14, right: 6), child: Icon(Icons.search, size: 24, color: kVert)),
            contentPadding: const EdgeInsets.symmetric(vertical: 16),
            border: bord,
            enabledBorder: bord,
            focusedBorder: bord.copyWith(borderSide: const BorderSide(color: kAccent, width: 2)),
          ),
        ),
      ),
      const SizedBox(width: 12),
      PopupMenuButton<String>(
        tooltip: 'Trier et filtrer',
        onSelected: (v) => v == 'prix' ? onFiltre() : onTri(v),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'recent', child: Text('Plus récents')),
          PopupMenuItem(value: 'prix_asc', child: Text('Prix croissant')),
          PopupMenuItem(value: 'prix_desc', child: Text('Prix décroissant')),
          PopupMenuItem(value: 'nom', child: Text('Nom A-Z')),
          PopupMenuDivider(),
          PopupMenuItem(value: 'prix', child: Text('Filtrer par prix…')),
        ],
        child: Container(
          width: 54,
          height: 54,
          decoration: const BoxDecoration(color: kAccent, shape: BoxShape.circle, boxShadow: kOmbre),
          child: const Icon(Icons.tune, size: 22, color: kSombre),
        ),
      ),
    ]);
  }
}

// ---------- Carte « codes promo / paniers » avec la bande verte ----------
class _CartePromo extends StatelessWidget {
  const _CartePromo();

  @override
  Widget build(BuildContext c) {
    Widget moitie(IconData icon, Color couleur, String titre, String sous, VoidCallback onTap) => Expanded(
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: couleur.withValues(alpha: .12), shape: BoxShape.circle),
                  child: Icon(icon, size: 24, color: couleur),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(sous, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: kGris)),
                  ]),
                ),
              ]),
            ),
          ),
        );
    void versCodes() => Navigator.push(c, MaterialPageRoute(builder: (_) => const CodesPromoScreen()));

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: kOmbre,
      ),
      child: Column(children: [
        IntrinsicHeight(
          child: Row(children: [
            moitie(Icons.confirmation_number, kAccentFonce, 'Codes promo', 'Top 5 du jour : -5 %', versCodes),
            const VerticalDivider(width: 1, indent: 14, endIndent: 14, color: kBord),
            moitie(Icons.workspace_premium, kBleu, 'Paniers', 'Packs à prix réduit',
                () => Navigator.push(c, MaterialPageRoute(builder: (_) => const PacksTab()))),
          ]),
        ),
      ]),
    );
  }
}

// ---------- Catégorie : pastille arrondie, image ronde à gauche, nom à droite ----------
class _PastilleCategorie extends StatelessWidget {
  final String nom;
  final String? image;
  final bool choisi;
  final VoidCallback onTap;
  const _PastilleCategorie({required this.nom, required this.image, required this.choisi, required this.onTap});

  @override
  Widget build(BuildContext c) => AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: ShapeDecoration(color: choisi ? kVertClair : Colors.white, shape: const StadiumBorder(), shadows: choisi ? null : kOmbre),
        child: Material(
        color: Colors.transparent,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 50,
            padding: const EdgeInsets.fromLTRB(4, 4, 18, 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              // Image ronde, cerclée de blanc (de jaune quand la catégorie est choisie)
              Container(
                width: 42,
                height: 42,
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(shape: BoxShape.circle, color: kFondImage),
                child: ClipOval(
                  child: image == null
                      ? const ColoredBox(color: Colors.white, child: Center(child: Icon(Icons.apps, color: kVert, size: 22)))
                      : Image.asset(image!, fit: BoxFit.cover, cacheWidth: 120, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                ),
              ),
              const SizedBox(width: 10),
              Text(nom, style: TextStyle(color: choisi ? kVertFonce : kSombre, fontSize: 14, fontWeight: choisi ? FontWeight.w700 : FontWeight.w500)),
            ]),
          ),
        ),
        ),
      );
}

// ---------- Bandeau animé (haut du catalogue) ----------
// Trois images qui s'enchaînent en boucle, comme une courte vidéo : chaque image avance
// doucement (zoom lent), puis laisse place à la suivante en fondu. Le fond du bandeau
// reprend la couleur du bord de l'image, pour qu'elle s'y fonde sans cadre.
// Pour ajouter une image : la mettre dans assets/images/banniere/ et l'ajouter ici.
class _Diapo {
  final String image, surtitre, titre, texte;
  final Color fond;
  const _Diapo(this.image, this.fond, this.surtitre, this.titre, this.texte);
}

const _diapos = [
  _Diapo('assets/images/banniere/1_sac.jpg', Color(0xFFFFC032), 'PRODUITS FRAIS', 'Le marché\nchez vous', 'Fruits, légumes et bien plus'),
  _Diapo('assets/images/banniere/2_panier.jpg', Color(0xFFDCE0B9), 'PRODUCTEURS LOCAUX', 'Le goût\ndu terroir', 'Achetez directement aux agriculteurs'),
  _Diapo('assets/images/banniere/3_livreur.jpg', Color(0xFFE5E1D2), 'LIVRAISON RAPIDE', 'Livré à\nvotre porte', 'Mobile Money ou paiement à la livraison'),
];

class _Banniere extends StatefulWidget {
  const _Banniere();
  @override
  State<_Banniere> createState() => _BanniereState();
}

class _BanniereState extends State<_Banniere> {
  static const _duree = Duration(milliseconds: 4500);
  int _page = 0;
  Timer? _minuteur;

  @override
  void initState() {
    super.initState();
    _minuteur = Timer.periodic(_duree, (_) {
      if (mounted) setState(() => _page = (_page + 1) % _diapos.length);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final d in _diapos) {
      precacheImage(AssetImage(d.image), context);
    }
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final d = _diapos[_page];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: AspectRatio(
              aspectRatio: 2.15,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 800),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  child: _carte(d, key: ValueKey(_page)),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < _diapos.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == _page ? 22 : 7,
              height: 7,
              decoration: BoxDecoration(color: i == _page ? kVert : kBord, borderRadius: BorderRadius.circular(4)),
            ),
        ],
      ),
    ]);
  }

  Widget _carte(_Diapo d, {Key? key}) => ColoredBox(
        key: key,
        color: d.fond,
        child: Stack(fit: StackFit.expand, children: [
          // Image à droite, qui avance doucement ; son bord gauche se fond dans le fond du bandeau
          Align(
            alignment: Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: .56,
              heightFactor: 1,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => const LinearGradient(
                  colors: [Colors.transparent, Colors.black],
                  stops: [0, .28],
                ).createShader(r),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 1, end: 1.09),
                  duration: _duree + const Duration(milliseconds: 800),
                  builder: (_, z, enfant) => Transform.scale(scale: z, child: enfant),
                  child: Image.asset(d.image, fit: BoxFit.cover, filterQuality: FilterQuality.high),
                ),
              ),
            ),
          ),
          // Texte à gauche
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: .55,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: kVert, borderRadius: BorderRadius.circular(6)),
                    child: Text(d.surtitre, style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: .6)),
                  ),
                  const SizedBox(height: 6),
                  Text(d.titre, style: const TextStyle(color: kSombre, fontSize: 20, height: 1.08, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(d.texte, style: const TextStyle(color: kSombre, fontSize: 11, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TousLesProduits())),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                      decoration: BoxDecoration(color: kVert, borderRadius: BorderRadius.circular(30)),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('Commander', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                        SizedBox(width: 6),
                        CircleAvatar(radius: 10, backgroundColor: Colors.white, child: Icon(Icons.arrow_forward, size: 13, color: kVert)),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      );
}

// ---------- Le produit seul, détouré, qui flotte doucement ----------
// Aucune bordure, aucun texte : nom, prix, panier… ne s'affichent que sur la page détail.
// Le produit monte et descend en s'inclinant légèrement ; son ombre au sol
// rétrécit et s'éclaircit quand il s'élève.
class ModeleProduit extends StatefulWidget {
  final Map<String, dynamic> p;
  /// Durée d'un cycle complet (montée + descente).
  final Duration duree;
  /// Petite ombre posée au sol sous le produit.
  final bool ombre;
  /// false : produit immobile (liste du catalogue). L'animation reste sur la page détail.
  final bool anime;
  const ModeleProduit(this.p, {super.key, this.duree = const Duration(milliseconds: 3600), this.ombre = true, this.anime = true});
  @override
  State<ModeleProduit> createState() => _ModeleState();
}

class _ModeleState extends State<ModeleProduit> with SingleTickerProviderStateMixin {
  late final AnimationController _flot;

  @override
  void initState() {
    super.initState();
    // Phase différente pour chaque produit : ils ne flottent pas tous en même temps.
    final phase = ('${widget.p['id']}'.hashCode.abs() % 1000) / 1000;
    _flot = AnimationController(vsync: this, duration: widget.duree)..value = phase;
    if (widget.anime) _flot.repeat();
  }

  @override
  void dispose() {
    _flot.dispose();
    super.dispose();
  }

  // Produits dont la photo ne peut pas être détourée (tas de grains, etc.) : médaillon rond.
  Widget _repli(String? photo) => photo == null
      ? const SizedBox.shrink()
      : Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: ClipOval(child: _reseau(photo, BoxFit.cover)),
          ),
        );

  // Image gardée sur le téléphone après le premier téléchargement : plus besoin de la redemander.
  // memCacheWidth : décodée à la taille affichée, pas en pleine résolution (mémoire, fluidité).
  Widget _reseau(String url, BoxFit fit, {Widget Function()? erreur}) => CachedNetworkImage(
        imageUrl: url,
        fit: fit,
        memCacheWidth: 500,
        fadeInDuration: const Duration(milliseconds: 250),
        errorWidget: (_, _, _) => erreur?.call() ?? const SizedBox.shrink(),
      );

  @override
  Widget build(BuildContext c) {
    final modele = widget.p['photo_modele_url'] as String?;
    final photo = widget.p['photo_url'] as String?;
    final Widget image = modele != null ? _reseau(modele, BoxFit.contain, erreur: () => _repli(photo)) : _repli(photo);
    // Catalogue : produit posé, sans animation.
    if (!widget.anime) {
      return Padding(padding: const EdgeInsets.only(bottom: 6), child: image);
    }
    // Respecte le réglage « réduire les animations » du système.
    final immobile = MediaQuery.of(c).disableAnimations;
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (_, box) {
          final amplitude = box.maxHeight.isFinite ? box.maxHeight * .06 : 8.0;
          return AnimatedBuilder(
            animation: _flot,
            child: image,
            builder: (_, enfant) {
              final t = immobile ? 0.0 : _flot.value * 2 * math.pi;
              final hauteur = (math.sin(t) + 1) / 2; // 0 = au sol, 1 = au plus haut
              return Stack(fit: StackFit.expand, children: [
                if (widget.ombre)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      widthFactor: .5 - .12 * hauteur,
                      child: AspectRatio(
                        aspectRatio: 7,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(50),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .24 - .1 * hauteur), blurRadius: 14 + 6 * hauteur, spreadRadius: 1)],
                          ),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.only(bottom: widget.ombre ? amplitude + 8 : amplitude),
                  child: Transform.translate(
                    offset: Offset(0, -amplitude * hauteur),
                    child: Transform.rotate(
                      angle: immobile ? 0 : math.cos(t) * .045, // environ ±2,5°
                      child: enfant,
                    ),
                  ),
                ),
              ]);
            },
          );
        },
      ),
    );
  }
}

/// Ouvre la page du produit avec un fondu + léger zoom.
void ouvrirProduit(BuildContext c, Map<String, dynamic> p) => Navigator.push(
      c,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (_, _, _) => ProduitDetail(p),
        transitionsBuilder: (_, a, _, enfant) {
          final v = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
          return FadeTransition(opacity: v, child: ScaleTransition(scale: Tween(begin: .92, end: 1.0).animate(v), child: enfant));
        },
      ),
    );

/// Carte produit épurée : image carrée arrondie, puis nom, prix et ville, directement sur le fond de la page.
/// Le toucher ouvre la page détail (l'ajout au panier se fait là-bas).
class ProduitCard extends StatelessWidget {
  final Map<String, dynamic> p;
  const ProduitCard(this.p, {super.key});

  /// Ancien prix si le produit est en promotion (champ « prix_promo » ou « ancien_prix » renvoyé par l'API).
  static (num prix, num? ancien) prixAffiches(Map<String, dynamic> p) {
    final base = n(p['prix_unitaire']);
    final promo = p['prix_promo'] == null ? null : n(p['prix_promo']);
    if (promo != null && promo > 0 && promo < base) return (promo, base);
    final ancien = p['ancien_prix'] == null ? null : n(p['ancien_prix']);
    if (ancien != null && ancien > base) return (base, ancien);
    return (base, null);
  }

  @override
  Widget build(BuildContext c) {
    final fav = c.watch<Favs>().has(p['id']);
    final (prix, ancien) = prixAffiches(p);
    final reduction = ancien == null ? 0 : ((1 - prix / ancien) * 100).round();
    final lieu = '${M(p['producteur'])['ville'] ?? ''}'.trim();
    // Majuscule à chaque mot : « akanda » -> « Akanda »
    final lieuAffiche = lieu.split(' ').map((m) => m.isEmpty ? m : m[0].toUpperCase() + m.substring(1)).join(' ');
    return Semantics(
      button: true,
      label: '${p['nom']}, ${fcfa(prix)}',
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => ouvrirProduit(c, p),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Image carrée aux coins arrondis
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(children: [
                  Positioned.fill(child: Padding(padding: const EdgeInsets.all(12), child: ModeleProduit(p, anime: false, ombre: false))),
                  // Favori : petit cercle blanc en haut à droite
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: () => c.read<Favs>().toggle(c, p),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: kOmbre),
                        child: Icon(fav ? Icons.favorite : Icons.favorite_border, size: 17, color: fav ? kRouge : kSombre),
                      ),
                    ),
                  ),
                  // Réduction en bas à gauche
                  if (reduction > 0)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(color: kRouge, borderRadius: BorderRadius.circular(6)),
                        child: Text('-$reduction%', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  // « + » : ajoute directement au panier
                  if (n(p['stock']) > 0)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: Material(
                        color: kVert,
                        shape: const CircleBorder(),
                        elevation: 3,
                        shadowColor: const Color(0x5500613A),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () {
                            final opts = L(p['options']);
                            c.read<Cart>().add(p, 1, option: opts.isEmpty ? null : opts.first);
                            snack(c, '${p['nom']} ajouté au panier');
                          },
                          child: const SizedBox(width: 36, height: 36, child: Icon(Icons.add, color: Colors.white, size: 22)),
                        ),
                      ),
                    ),
                ]),
            ),
          ),
          const SizedBox(height: 8),
          Text('${p['nom']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kSombre)),
          if (p['mode_vente'] == 'GROS' || p['mode_vente'] == 'LES_DEUX')
            Text(p['mode_vente'] == 'GROS' ? 'En gros · ${p['unite']}' : 'Détail et gros', style: const TextStyle(fontSize: 11.5, color: kBleu, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: fcfa(prix), style: const TextStyle(fontWeight: FontWeight.w700, color: kVertFonce, fontSize: 14.5)),
              if (ancien != null)
                TextSpan(text: '  ${fcfa(ancien)}', style: const TextStyle(fontSize: 11.5, color: kGris, decoration: TextDecoration.lineThrough)),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (lieu.isNotEmpty) ...[
            const SizedBox(height: 3),
            Row(children: [
              const Icon(Icons.location_on_outlined, size: 14, color: kGris),
              const SizedBox(width: 3),
              Expanded(child: Text(lieuAffiche, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kGris))),
            ]),
          ],
        ]),
      ),
    );
  }
}

// ---------- Images des catégories (fichiers dans assets/images/categories/) ----------
String? imageCategorie(String libelle) {
  final l = libelle.toLowerCase();
  const dossier = 'assets/images/categories';
  if (l.contains('médicinal') || l.contains('medicinal')) return '$dossier/medicinales.jpg';
  if (l.contains('plant') || l.contains('semence')) return '$dossier/plants.jpg';
  if (l.contains('cueillette')) return '$dossier/cueillette.jpg';
  if (l.contains('œuf') || l.contains('oeuf') || l.contains('lait')) return '$dossier/oeufs.jpg';
  if (l.contains('céréale') || l.contains('cereale') || l.contains('légumineuse') || l.contains('legumineuse')) return '$dossier/cereales.jpg';
  if (l.contains('pice')) return '$dossier/epices.jpg';
  if (l.contains('fruit')) return '$dossier/fruits.jpg';
  if (l.contains('légume') || l.contains('legume')) return '$dossier/legumes.jpg';
  if (l.contains('tubercule')) return '$dossier/tubercules.jpg';
  if (l.contains('poisson')) return '$dossier/poissons.jpg';
  if (l.contains('transform')) return '$dossier/transformes.jpg';
  if (l.contains('viande')) return '$dossier/viandes.jpg';
  if (l.contains('boisson')) return '$dossier/boissons.jpg';
  return null;
}

// ---------- Bannière qui défile automatiquement ----------
// ---------- Les produits apparaissent en glissant vers le haut ----------
class _Apparition extends StatelessWidget {
  final int index;
  final Widget child;
  const _Apparition({required this.index, required this.child});
  @override
  Widget build(BuildContext c) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 350 + (index % 8) * 70),
        curve: Curves.easeOutCubic,
        builder: (_, v, enfant) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 24 * (1 - v)), child: enfant)),
        child: child,
      );
}

class ProduitDetail extends StatefulWidget {
  final Map<String, dynamic> p;
  const ProduitDetail(this.p, {super.key});
  @override
  State<ProduitDetail> createState() => _PDState();
}

class _PDState extends State<ProduitDetail> {
  int q = 1;
  Map<String, dynamic>? sel;
  /// Achat en gros (produits vendus « en gros et au détail »).
  bool gros = false;
  @override
  void initState() {
    super.initState();
    final o = L(widget.p['options']);
    if (o.isNotEmpty) sel = o.first;
  }

  @override
  Widget build(BuildContext c) {
    final p = widget.p, pr = M(p['producteur']);
    final modeV = '${p['mode_vente'] ?? 'DETAIL'}';
    final deuxPrix = modeV == 'LES_DEUX' && gros;
    final opts = deuxPrix || modeV == 'GROS' ? <Map<String, dynamic>>[] : L(p['options']);
    final prix = deuxPrix ? n(p['prix_gros']) : (sel != null && opts.isNotEmpty ? n(sel!['prix_unitaire']) : n(p['prix_unitaire']));
    final uniteAff = deuxPrix ? '${p['unite_gros'] ?? 'lot'}' : (opts.isNotEmpty ? '${sel?['libelle'] ?? p['unite']}' : '${p['unite']}');
    final fav = c.watch<Favs>().has(p['id']);
    final contenance = deuxPrix && n(p['contenance_gros']) > 1 ? n(p['contenance_gros']) : 1;
    final stock = n(p['stock']) ~/ contenance;
    void boutique() => Navigator.push(c, MaterialPageRoute(builder: (_) => BoutiqueProducteur(pr['id'])));

    final categorie = '${M(p['categorie'])['libelle'] ?? ''}';
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // ---------- Grande image sur fond chaud ----------
              Container(
                height: MediaQuery.sizeOf(c).height * .44,
                color: kFondImage,
                child: SafeArea(
                  bottom: false,
                  child: Stack(children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(44, 70, 44, 26),
                        child: ModeleProduit(p, duree: const Duration(milliseconds: 4500)),
                      ),
                    ),
                    Positioned(
                      left: 18,
                      top: 10,
                      child: _BoutonRond(icon: Icons.arrow_back_ios_new, taille: 48, onTap: () => Navigator.maybePop(c)),
                    ),
                  ]),
                ),
              ),
              // ---------- Panneau blanc arrondi qui remonte sur l'image ----------
              Transform.translate(
                offset: const Offset(0, -30),
                child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                ),
                padding: const EdgeInsets.fromLTRB(22, 26, 22, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (categorie.isNotEmpty)
                    Text(categorie.toUpperCase(), style: const TextStyle(fontSize: 11.5, letterSpacing: 1.2, fontWeight: FontWeight.w600, color: kGris)),
                  const SizedBox(height: 4),
                  Text('${p['nom']}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.15, color: kSombre)),
                  const SizedBox(height: 10),
                  // Prix (orange) + sélecteur de quantité
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(fcfa(prix), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: kVertFonce)),
                        Text('par $uniteAff${modeV == 'GROS' || deuxPrix ? ' (en gros)' : ''}', style: const TextStyle(fontSize: 12, color: kGris)),
                      ]),
                    ),
                    _BoutonQte(icon: Icons.remove, clair: true, onTap: q > 1 ? () => setState(() => q--) : null),
                    SizedBox(width: 38, child: Text('$q', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                    _BoutonQte(icon: Icons.add, onTap: q < stock ? () => setState(() => q++) : null),
                  ]),
                  if (modeV == 'LES_DEUX') ...[
                    const SizedBox(height: 12),
                    Wrap(spacing: 10, children: [
                      _OptionPilule(texte: 'Au détail · ${fcfa(p['prix_unitaire'])} / ${p['unite']}', choisi: !gros, onTap: () => setState(() { gros = false; q = 1; })),
                      _OptionPilule(texte: 'En gros · ${fcfa(p['prix_gros'])} / ${p['unite_gros'] ?? 'lot'}', choisi: gros, onTap: () => setState(() { gros = true; q = 1; })),
                    ]),
                  ],
                  if (modeV == 'GROS' || deuxPrix)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('Achat en gros : livraison par un livreur avec véhicule (à partir de 5 000 FCFA par tour).', style: TextStyle(fontSize: 12, color: kGris)),
                    ),
                  const SizedBox(height: 10),
                  // Producteur • localisation
                  InkWell(
                    onTap: boutique,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        const Icon(Icons.storefront_outlined, size: 18, color: kGris),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text('${pr['nom_exploitation'] ?? ''}',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, color: kGris)),
                        ),
                        if ('${pr['localisation'] ?? ''}'.isNotEmpty) ...[
                          const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('•', style: TextStyle(color: kGris))),
                          const Icon(Icons.location_on_outlined, size: 16, color: kVert),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text('${pr['localisation']}',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, color: kGris)),
                          ),
                        ],
                        const Icon(Icons.chevron_right, size: 18, color: kGris),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Pastilles vertes
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _Pastille('${p['stock']} ${p['unite']} en stock'),
                    const _Pastille('Livraison à domicile'),
                  ]),
                  const SizedBox(height: 16),
                  _AvisProduit(p['id']),
                  if ('${p['description'] ?? ''}'.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Description', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    _DescriptionDepliable('${p['description']}'),
                  ],
                  if (opts.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Options', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      for (final o in opts)
                        _OptionPilule(
                          texte: '${o['libelle']} · ${fcfa(o['prix_unitaire'])}',
                          choisi: sel != null && sel!['id'] == o['id'],
                          onTap: () => setState(() => sel = o),
                        ),
                    ]),
                  ],
                ]),
              ),
              ),
            ]),
          ),
        ),
        // ---------- Barre du bas : favori + ajout au panier ----------
        Container(
          decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x122B2A28), blurRadius: 20, offset: Offset(0, -4))]),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
              child: Row(children: [
                Material(
                  color: kVert,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => c.read<Favs>().toggle(c, p),
                    child: SizedBox(
                      width: 60,
                      height: 56,
                      child: Icon(fav ? Icons.favorite : Icons.favorite_border, color: Colors.white, size: 26),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: FilledButton(
                      
                      onPressed: stock <= 0
                          ? null
                          : () {
                              c.read<Cart>().add(p, q, option: opts.isEmpty ? null : sel, gros: gros);
                              snack(c, 'Ajouté au panier');
                            },
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          stock <= 0 ? 'Rupture de stock' : 'Ajouter au panier (${fcfa(prix * q)})',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Pastille extends StatelessWidget {
  final String texte;
  const _Pastille(this.texte);
  @override
  Widget build(BuildContext c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: kVertClair, borderRadius: BorderRadius.circular(20)),
        child: Text(texte, style: const TextStyle(color: kVertFonce, fontSize: 12.5, fontWeight: FontWeight.w600)),
      );
}

class _OptionPilule extends StatelessWidget {
  final String texte;
  final bool choisi;
  final VoidCallback onTap;
  const _OptionPilule({required this.texte, required this.choisi, required this.onTap});
  @override
  Widget build(BuildContext c) => Material(
        color: choisi ? kVertClair : Colors.white,
        shape: StadiumBorder(side: BorderSide(color: choisi ? kVert : kBord, width: choisi ? 1.6 : 1)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Text(texte,
                style: TextStyle(fontSize: 15, color: choisi ? kVertFonce : kSombre, fontWeight: choisi ? FontWeight.w600 : FontWeight.w400)),
          ),
        ),
      );
}

/// Bouton rond de quantité : « − » orange clair, « + » orange, gris quand inactif.
class _BoutonQte extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool clair;
  const _BoutonQte({required this.icon, required this.onTap, this.clair = false});
  @override
  Widget build(BuildContext c) => Material(
        color: onTap == null ? kBord : (clair ? kVertClair : kVert),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 36, height: 36, child: Icon(icon, size: 20, color: onTap == null ? kGris : (clair ? kVertFonce : Colors.white))),
        ),
      );
}

/// Description coupée à 3 lignes, avec « Lire plus » en vert.
class _DescriptionDepliable extends StatefulWidget {
  final String texte;
  const _DescriptionDepliable(this.texte);
  @override
  State<_DescriptionDepliable> createState() => _DDState();
}

class _DDState extends State<_DescriptionDepliable> {
  bool ouvert = false;
  @override
  Widget build(BuildContext c) {
    const style = TextStyle(fontSize: 15.5, color: kGris, height: 1.45);
    final long = widget.texte.length > 140;
    final coupe = long && !ouvert;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(widget.texte, style: style, maxLines: coupe ? 3 : null, overflow: coupe ? TextOverflow.ellipsis : null),
      if (long)
        GestureDetector(
          onTap: () => setState(() => ouvert = !ouvert),
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(ouvert ? 'Réduire' : 'Lire plus', style: const TextStyle(color: kVert, fontSize: 15.5, fontWeight: FontWeight.w600)),
          ),
        ),
    ]);
  }
}

// ---------- Favoris ----------
class FavorisScreen extends StatelessWidget {
  const FavorisScreen({super.key});
  @override
  Widget build(BuildContext c) {
    final f = c.watch<Favs>();
    return Scaffold(
      appBar: AppBar(title: const Text('Mes favoris')),
      body: AsyncV<List<Map<String, dynamic>>>(
        key: ValueKey(f.ids.length),
        loader: () => f.liste(),
        builder: (x, l, re) => RefreshIndicator(
          onRefresh: re,
          child: l.isEmpty
              ? ListView(children: const [Empty('Aucun favori.\nTouchez le cœur sur un produit pour l’enregistrer.')])
              : ListView(padding: const EdgeInsets.all(8), children: [
                  for (final p in l)
                    Card(
                      child: ListTile(
                        leading: ClipRRect(borderRadius: BorderRadius.circular(8), child: Img(p['photo_url'], h: 56, w: 56)),
                        title: Text('${p['nom']}'),
                        subtitle: Text('${fcfa(p['prix_unitaire'])} / ${p['unite']}'),
                        trailing: IconButton(icon: const Icon(Icons.favorite), onPressed: () => x.read<Favs>().toggle(x, p)),
                        onTap: () => Navigator.push(x, MaterialPageRoute(builder: (_) => ProduitDetail(p))),
                      ),
                    ),
                ]),
        ),
      ),
    );
  }
}

// ---------- Packs (paniers thématiques) ----------
class PacksTab extends StatelessWidget {
  const PacksTab({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(leading: backBtn(c), title: const Text('Paniers thématiques')),
        body: AsyncV<List<Map<String, dynamic>>>(
          loader: () async => L((await Api.i.get('/packs'))['data']),
          builder: (x, l, re) => RefreshIndicator(
            onRefresh: re,
            child: l.isEmpty
                ? ListView(children: const [Empty('Aucun panier thématique pour le moment')])
                : ListView(padding: const EdgeInsets.all(8), children: [
                    for (final pk in l)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              const Icon(Icons.card_giftcard),
                              const SizedBox(width: 8),
                              Expanded(child: Text('${pk['nom']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                              Text(fcfa(pk['prix']), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            ]),
                            if ('${pk['description'] ?? ''}'.isNotEmpty) Text('${pk['description']}'),
                            const SizedBox(height: 6),
                            for (final pp in L(pk['produits'])) Text('• ${M(pp['pivot'])['quantite']} × ${pp['nom']}', style: const TextStyle(fontSize: 13)),
                            if (n(pk['valeur_normale']) > n(pk['prix']))
                              Padding(padding: const EdgeInsets.only(top: 4), child: Text('Vous économisez ${fcfa(n(pk['valeur_normale']) - n(pk['prix']))}', style: const TextStyle(fontWeight: FontWeight.w600))),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                icon: const Icon(Icons.add_shopping_cart),
                                label: const Text('Ajouter au panier'),
                                onPressed: () {
                                  x.read<Cart>().addPack(pk, 1);
                                  snack(x, '${pk['nom']} ajouté au panier');
                                },
                              ),
                            ),
                          ]),
                        ),
                      ),
                  ]),
          ),
        ),
      );
}
// ---------- Panier ----------
class PanierTab extends StatelessWidget {
  const PanierTab({super.key});
  @override
  Widget build(BuildContext c) {
    final cart = c.watch<Cart>();
    return Scaffold(
      appBar: AppBar(leading: backBtn(c), title: const Text('Mon panier'), actions: [if (!cart.isEmpty) IconButton(icon: const Icon(Icons.delete_sweep), onPressed: cart.clear)]),
      body: cart.isEmpty
          ? const Empty('Votre panier est vide.\nParcourez le catalogue ou les packs pour ajouter des produits.')
          : ListView(padding: const EdgeInsets.all(8), children: [
              for (final i in cart.items)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(children: [
                      ClipRRect(borderRadius: BorderRadius.circular(8), child: Img(i['photo'], h: 70, w: 70)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${i['nom']}${i['option_label'] != null ? ' (${i['option_label']})' : ''}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text('${fcfa(i['prix'])} / ${i['unite']}', style: const TextStyle(fontSize: 12)),
                          Row(children: [
                            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.remove_circle_outline), onPressed: () => cart.setQty(cart.keyOf(i), n(i['qty']).toInt() - 1)),
                            Text('${i['qty']}'),
                            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.add_circle_outline), onPressed: () => cart.setQty(cart.keyOf(i), n(i['qty']).toInt() + 1)),
                            const Spacer(),
                            Text(fcfa(n(i['prix']) * n(i['qty'])), style: const TextStyle(fontWeight: FontWeight.w600)),
                          ]),
                        ]),
                      ),
                    ]),
                  ),
                ),
              for (final p in cart.packs)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.card_giftcard),
                    title: Text('${p['nom']}'),
                    subtitle: Text('${fcfa(p['prix'])} × ${p['qty']} = ${fcfa(n(p['prix']) * n(p['qty']))}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => cart.setPackQty(p['id'], n(p['qty']).toInt() - 1)),
                      Text('${p['qty']}'),
                      IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () => cart.setPackQty(p['id'], n(p['qty']).toInt() + 1)),
                    ]),
                  ),
                ),
            ]),
      bottomNavigationBar: cart.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [const Text('Sous-total'), Text(fcfa(cart.total), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))])),
                  FilledButton(
                    onPressed: () {
                      final a = c.read<Auth>();
                      if (a.user == null) {
                        Navigator.push(c, MaterialPageRoute(builder: (_) => const LoginScreen(checkout: true)));
                      } else if (a.role != 'client') {
                        snack(c, 'Seuls les clients peuvent commander.', err: true);
                      } else {
                        Navigator.push(c, MaterialPageRoute(builder: (_) => const Checkout()));
                      }
                    },
                    child: const Text('Commander'),
                  ),
                ]),
              ),
            ),
    );
  }
}

// ---------- Connexion / Inscription ----------
void afterAuth(BuildContext c, bool checkout) {
  final nav = Navigator.of(c);
  final a = c.read<Auth>();
  final cart = c.read<Cart>();
  c.read<Favs>().fusionner();
  nav.popUntil((r) => r.isFirst);
  if (checkout && a.role == 'client' && !cart.isEmpty) nav.push(MaterialPageRoute(builder: (_) => const Checkout()));
}

class LoginScreen extends StatefulWidget {
  final bool checkout;
  const LoginScreen({super.key, this.checkout = false});
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  static const _vert = kVert;
  final id = TextEditingController(), pw = TextEditingController();
  bool busy = false, cache = true;

  @override
  void dispose() {
    id.dispose();
    pw.dispose();
    super.dispose();
  }

  void inscription() => Navigator.push(context, MaterialPageRoute(builder: (_) => InscriptionScreen(checkout: widget.checkout, depuisConnexion: true)));

  Future<void> connexion() async {
    if (id.text.trim().isEmpty || pw.text.isEmpty) return snack(context, 'Renseignez votre identifiant et votre mot de passe', err: true);
    setState(() => busy = true);
    final ok = await run(context, () => context.read<Auth>().login(id.text.trim(), pw.text));
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) afterAuth(context, widget.checkout);
  }

  Widget _champ(String label, TextEditingController ctrl, {bool compact = false, String? hint, bool masque = false, Widget? suffix, TextInputType? type, TextInputAction? action, VoidCallback? valider}) {
    OutlineInputBorder bord(Color couleur, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: couleur, width: w));
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 12 : 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: compact ? 13 : 15, fontWeight: FontWeight.w600)),
        SizedBox(height: compact ? 6 : 8),
        TextField(
          controller: ctrl,
          obscureText: masque,
          style: TextStyle(fontSize: compact ? 14 : 16),
          keyboardType: type,
          textInputAction: action,
          onSubmitted: valider == null ? null : (_) => valider(),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: kGris, fontSize: compact ? 13 : 15),
            filled: true,
            fillColor: Colors.white,
            isDense: compact,
            contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: compact ? 12 : 16),
            suffixIcon: suffix,
            suffixIconConstraints: compact ? const BoxConstraints(minWidth: 40, minHeight: 40) : null,
            enabledBorder: bord(kBord),
            focusedBorder: bord(_vert, 2),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext c) {
    final large = MediaQuery.sizeOf(c).width > 760;

    final compact = !large;
    final formulaire = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('Salut, bienvenue !',
          textAlign: TextAlign.center, style: TextStyle(fontSize: large ? 44 : 26, fontWeight: FontWeight.w800, height: 1.1)),
      SizedBox(height: compact ? 8 : 10),
      SizedBox(height: compact ? 20 : 28),
      _champ('Adresse e-mail', id, compact: compact, hint: 'exemple@gmail.com', type: TextInputType.emailAddress, action: TextInputAction.next),
      _champ('Mot de passe', pw,
          compact: compact,
          masque: cache,
          action: TextInputAction.done,
          valider: busy ? null : connexion,
          suffix: IconButton(
            icon: Icon(cache ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: compact ? 20 : 24),
            onPressed: () => setState(() => cache = !cache),
          )),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: () async {
            final identifiant = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => MotDePasseOublie(identifiant: id.text.trim())));
            if (identifiant != null && mounted) setState(() => id.text = identifiant);
          },
          child: const Text('Mot de passe oublié ?'),
        ),
      ),
      SizedBox(
        width: double.infinity,
        height: compact ? 46 : 52,
        child: FilledButton(
          onPressed: busy ? null : connexion,
          style: FilledButton.styleFrom(
            backgroundColor: _vert,
            textStyle: TextStyle(fontSize: compact ? 15 : 16, fontWeight: FontWeight.bold),
          ),
          child: busy
              ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Se connecter'),
        ),
      ),
      SizedBox(height: compact ? 10 : 16),
      Center(
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.center, children: [
          const Text('Pas encore de compte ?'),
          TextButton(onPressed: inscription, child: const Text('Créer un compte', style: TextStyle(fontWeight: FontWeight.bold))),
        ]),
      ),
    ]);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [
          const LogoVGO(taille: 34, avecNom: false),
          const SizedBox(width: 10),
          const Text('VivriersGo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ]),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 0, 20, compact ? 20 : 32),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: large ? 960 : 380),
              child: large
                  ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                      Expanded(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: formulaire)),
                      const SizedBox(width: 40),
                      const SizedBox(width: 400, height: 400, child: VitrineFlottante()),
                    ])
                  : Column(children: [
                      const SizedBox(height: 180, child: VitrineFlottante()),
                      const SizedBox(height: 4),
                      formulaire,
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------- Validation de commande : zone, créneau, code promo, paiement ----------
class Checkout extends StatefulWidget {
  const Checkout({super.key});
  @override
  State<Checkout> createState() => _CheckoutState();
}

class _CheckoutState extends State<Checkout> {
  final repere = TextEditingController(), ville = TextEditingController(text: 'Libreville'), promo = TextEditingController(), tel = TextEditingController();
  List<Map<String, dynamic>> zones = [];
  String? zone, promoErr;
  String creneau = 'IMMEDIAT', mode = 'ESPECES';
  Map<String, dynamic>? est;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final cl = M(M(context.read<Auth>().user)['client']);
    repere.text = '${cl['repere'] ?? ''}';
    if ('${cl['ville'] ?? ''}'.isNotEmpty) ville.text = '${cl['ville']}';
    loadZones();
  }

  Future<void> loadZones() async {
    try {
      final z = L((await Api.i.get('/zones'))['data']);
      if (!mounted) return;
      final q = '${M(M(context.read<Auth>().user)['client'])['quartier'] ?? ''}'.toLowerCase();
      final m = z.where((e) => '${e['nom']}'.toLowerCase() == q);
      setState(() {
        zones = z;
        if (m.isNotEmpty) zone = '${m.first['id']}';
      });
      await estimer();
    } on ApiError catch (e) {
      if (!mounted) return;snack(context, e.message, err: true);
    }
  }

  Future<void> estimer() async {
    if (zone == null) {
      setState(() => est = null);
      return;
    }
    final cart = context.read<Cart>();
    Future<Map<String, dynamic>> appel(String code) async =>
        M((await Api.i.post('/commandes/estimer', {...cart.payload(), 'id_zone': int.parse(zone!), 'code_promo': code}))['data']);
    try {
      final d = await appel(promo.text.trim());
      if (mounted) setState(() { est = d; promoErr = null; });
    } on ApiError catch (e) {
      if (promo.text.trim().isNotEmpty) {
        try {
          final d = await appel('');
          if (mounted) setState(() { est = d; promoErr = e.message; });
        } on ApiError catch (e2) {
          if (mounted) setState(() { est = null; promoErr = e2.message; });
        }
      } else if (mounted) {
        setState(() { est = null; promoErr = e.message; });
      }
    }
  }

  Future<void> submit() async {
    final cart = context.read<Cart>();
    if (zone == null) return snack(context, 'Choisissez votre zone de livraison', err: true);
    if (repere.text.trim().isEmpty) return snack(context, 'Précisez votre adresse (repère)', err: true);
    if ((mode == 'AIRTEL_MONEY' || mode == 'MOOV_MONEY') && tel.text.trim().isEmpty) return snack(context, 'Numéro de paiement requis', err: true);
    final nav = Navigator.of(context);
    final m = ScaffoldMessenger.of(context);
    var cmds = <Map<String, dynamic>>[];
    setState(() => busy = true);
    final ok = await run(context, () async {
      final r = await Api.i.post('/commandes', {
        ...cart.payload(),
        'id_zone': int.parse(zone!),
        'ville': ville.text.trim(),
        'repere': repere.text.trim(),
        'creneau': creneau,
        'code_promo': promo.text.trim(),
        'mode_paiement': mode,
        'telephone_paiement': tel.text.trim(),
      });
      cmds = L(r['data']);
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) return;
    cart.clear();
    final refus = cmds.any((x) => x['statut'] == 'EN_ATTENTE_PAIEMENT');
    nav.popUntil((r) => r.isFirst);
    m.showSnackBar(SnackBar(
      content: Text(refus ? 'Paiement refusé. Réessayez depuis l’onglet Commandes.' : 'Commande enregistrée. Suivez-la dans l’onglet Commandes.'),
    ));
  }

  Widget ligne(String l, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(l, style: TextStyle(fontWeight: bold ? FontWeight.bold : null))),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.bold : null, fontSize: bold ? 18 : null)),
        ]),
      );

  @override
  Widget build(BuildContext c) {
    final cart = c.watch<Cart>();
    final e = est ?? <String, dynamic>{};
    return Scaffold(
      appBar: AppBar(title: const Text('Valider la commande')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Récapitulatif', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              for (final i in cart.items) ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('${i['qty']} × ${i['nom']}${i['option_label'] != null ? ' (${i['option_label']})' : ''}'), trailing: Text(fcfa(n(i['prix']) * n(i['qty'])))),
              for (final p in cart.packs) ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('${p['qty']} × ${p['nom']} (pack)'), trailing: Text(fcfa(n(p['prix']) * n(p['qty'])))),
              const Divider(),
              const Text('Livraison', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
             DropdownButtonFormField<String>(
          initialValue: zone,
          decoration: const InputDecoration(labelText: 'Zone / Quartier de livraison'),
          items: [
            for (final z in zones)
              DropdownMenuItem(value: '${z['id']}', child: Text('${z['nom']} (${fcfa(n(z['frais']))}${z['delai_heures'] != null ? ' · ~${z['delai_heures']} h' : ''})'))
          ],
          onChanged: (v) {
            setState(() => zone = v);
            estimer();
          },
        ),
              const SizedBox(height: 12),
              tf(ville, 'Ville'),
              tf(repere, 'Repère précis (ex : près du bar Guinness, maison à la belle peinture)', lines: 3),
              const Text('Créneau de livraison', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, children: [for (final x in creneaux.entries) ChoiceChip(label: Text(x.value), selected: creneau == x.key, onSelected: (_) => setState(() => creneau = x.key))]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: TextField(controller: promo, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Code promo', border: OutlineInputBorder()))),
                const SizedBox(width: 8),
                FilledButton.tonal(onPressed: estimer, child: const Text('Appliquer')),
              ]),
              if (promoErr != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(promoErr!, style: const TextStyle(fontSize: 12))),
              if (n(e['remise']) > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Code appliqué : ${e['promo'] ?? ''}', style: const TextStyle(fontSize: 12))),
              const SizedBox(height: 12),
              ligne('Sous-total', fcfa(e['sous_total'] ?? cart.total)),
              if (n(e['remise']) > 0) ligne('Remise', '- ${fcfa(e['remise'])}'),
              if (est != null) ligne('Frais de livraison${n(e['nb_commandes']) > 1 ? ' (${e['nb_commandes']} producteurs)' : ''}', n(e['frais']) == 0 ? 'Offerts' : fcfa(e['frais'])),
              if (est != null && e['type_livraison'] == 'VEHICULE')
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('Commande en gros : livraison par véhicule (${e['nb_tours'] ?? 1} tour(s)). Le prix est celui d’un tour multiplié par le nombre de tours.', style: const TextStyle(fontSize: 12, color: kBleu)),
                ),
              if (est == null) const Text('Choisissez une zone pour voir les frais de livraison.', style: TextStyle(fontSize: 12)),
              const Divider(),
              ligne('Total à payer', fcfa(e['total'] ?? cart.total), bold: true),
              const SizedBox(height: 8),
              const Text('Mode de paiement', style: TextStyle(fontWeight: FontWeight.bold)),
              RadioGroup<String>(
                groupValue: mode,
                onChanged: (v) => setState(() => mode = v!),
                child: Column(children: [for (final x in modes.entries) RadioListTile<String>(value: x.key, title: Text(x.value), contentPadding: EdgeInsets.zero)]),
              ),
              if (mode == 'AIRTEL_MONEY' || mode == 'MOOV_MONEY') tf(tel, 'Numéro Airtel Money ou Moov Money', type: TextInputType.phone),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: busy ? null : submit,
                  child: busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(mode == 'ESPECES' ? 'Confirmer la commande' : 'Payer ${fcfa(e['total'] ?? cart.total)}'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ---------- Commandes du client ----------
class MesCommandes extends StatelessWidget {
  const MesCommandes({super.key});
  @override
  Widget build(BuildContext c) {
    if (c.watch<Auth>().user == null) return const NeedLogin('Connectez-vous pour voir vos commandes.');
    return Scaffold(
      appBar: AppBar(leading: backBtn(c), title: const Text('Mes commandes')),
      body: CmdList('/commandes', const {'': 'Toutes', 'PAYEE': 'Payées', 'EN_PREPARATION': 'Préparation', 'EN_LIVRAISON': 'En livraison', 'LIVREE': 'Livrées', 'ANNULEE': 'Annulées'}, (m) => ClientCmd(m['id']), (m) => '${M(m['producteur'])['nom_exploitation'] ?? ''}'),
    );
  }
}

class ClientCmd extends StatelessWidget {
  final dynamic id;
  const ClientCmd(this.id, {super.key});

  Future<void> payer(BuildContext c, Future<void> Function() reload) async {
    var mode = 'AIRTEL_MONEY';
    final tel = TextEditingController();
    final ok = await showDialog<bool>(
      context: c,
      builder: (x) => StatefulBuilder(
        builder: (x, set) => AlertDialog(
          title: const Text('Paiement'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButton<String>(isExpanded: true, value: mode, items: [for (final e in modes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))], onChanged: (v) => set(() => mode = v!)),
            TextField(controller: tel, decoration: const InputDecoration(labelText: 'Numéro de paiement')),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Payer'))],
        ),
      ),
    );
    if (ok != true || !c.mounted) return;
    var statut = '';
    await run(c, () async {
      final r = await Api.i.post('/commandes/$id/payer', {'mode_paiement': mode, 'telephone_paiement': tel.text.trim()});
      statut = '${M(r['data'])['statut']}';
    });
    if (c.mounted) snack(c, statut == 'EN_ATTENTE_PAIEMENT' ? 'Paiement refusé, réessayez.' : 'Paiement enregistré.', err: statut == 'EN_ATTENTE_PAIEMENT');
    await reload();
  }

  @override
  Widget build(BuildContext c) => CmdDetail('/commandes/$id/suivi', 'Ma commande', (x, d, re) {
        final s = d['statut'];
        final remb = M(d['remboursement']);
        final paye = ['ACCEPTE', 'REMBOURSE'].contains(M(d['paiement'])['statut']);
        final codeLiv = '${d['code_livraison'] ?? ''}';
        return [
          if (codeLiv.isNotEmpty && ['PAYEE', 'EN_PREPARATION', 'PRETE_A_LIVRER', 'EN_LIVRAISON'].contains(s))
            Card(
              color: kVertClair,
              child: ListTile(
                leading: const Icon(Icons.pin, color: kVert),
                title: Text('Code de livraison : $codeLiv', style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 2)),
                subtitle: const Text('Donnez ce code au livreur uniquement quand vous avez reçu vos produits.'),
              ),
            ),
          // Suivi du livreur sur la carte pendant la course
          if (s == 'EN_LIVRAISON') CarteLivreur(d),
          if (remb.isNotEmpty) CarteRemboursement(remb),
          if (s == 'LIVREE')
            FilledButton.tonalIcon(
              icon: const Icon(Icons.star_outline),
              label: const Text('Noter les produits, le producteur et le livreur'),
              onPressed: () => Navigator.push(x, MaterialPageRoute(builder: (_) => NoterCommande(id))),
            ),
          if (paye) OutlinedButton.icon(icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('Télécharger le reçu (PDF)'), onPressed: () => ouvrirRecu(x, id)),
          if (s != 'EN_ATTENTE_PAIEMENT' && s != 'ANNULEE') boutonDiscussion(x, id),
          if (peutDemanderRemboursement(d))
            OutlinedButton.icon(
              icon: const Icon(Icons.report_problem_outlined),
              label: const Text('Signaler un problème / être remboursé'),
              onPressed: () => demanderRemboursement(x, id, re),
            ),
          if (s == 'EN_ATTENTE_PAIEMENT') FilledButton.icon(icon: const Icon(Icons.payment), label: const Text('Payer maintenant'), onPressed: () => payer(x, re)),
          if (s == 'EN_ATTENTE_PAIEMENT' || s == 'PAYEE')
            TextButton.icon(
              icon: const Icon(Icons.cancel),
              label: const Text('Annuler la commande'),
              onPressed: () async {
                if (await confirm(x, 'Annuler cette commande ?') && x.mounted) await call(x, () => Api.i.post('/commandes/$id/annuler', {}), re, 'Commande annulée');
              },
            ),
        ];
      });
}

// ---------- Boutique d'un producteur ----------
class BoutiqueProducteur extends StatelessWidget {
  final dynamic id;
  const BoutiqueProducteur(this.id, {super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Boutique du producteur')),
        body: AsyncV<Map<String, dynamic>>(
          loader: () async => M((await Api.i.get('/producteurs/$id'))['data']),
          builder: (x, d, re) {
            final l = L(d['produits']);
            return RefreshIndicator(
              onRefresh: re,
              child: CustomScrollView(slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            const CircleAvatar(radius: 26, child: Icon(Icons.agriculture)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${d['nom_exploitation']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                                Row(children: [
                                  const Icon(Icons.location_on, size: 16),
                                  const SizedBox(width: 4),
                                  Expanded(child: Text('${d['localisation'] ?? ''}')),
                                ]),
                              ]),
                            ),
                          ]),
                          if ('${d['description'] ?? ''}'.isNotEmpty) ...[const SizedBox(height: 10), Text('${d['description']}')],
                          const SizedBox(height: 10),
                          Chip(label: Text('${d['nb_produits']} produit(s) en ligne')),
                          const SizedBox(height: 6),
                          ResumeAvis(M(d['avis'])),
                        ]),
                      ),
                    ),
                  ),
                ),
                if (l.isEmpty)
                  const SliverToBoxAdapter(child: Empty('Aucun produit disponible pour le moment'))
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    sliver: SliverGrid(
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 220, childAspectRatio: .66, crossAxisSpacing: 14, mainAxisSpacing: 18),
                      // La ville du producteur est celle de la boutique ouverte
                      delegate: SliverChildBuilderDelegate((_, i) => ProduitCard({...l[i], 'producteur': l[i]['producteur'] ?? d}), childCount: l.length),
                    ),
                  ),
              ]),
            );
          },
        ),
      );
}
// ---------- Avis d'un produit (chargés à part pour ne pas ralentir la fiche) ----------
class _AvisProduit extends StatelessWidget {
  final dynamic id;
  const _AvisProduit(this.id);
  @override
  Widget build(BuildContext c) => FutureBuilder<dynamic>(
        future: Api.i.get('/produits/$id'),
        builder: (_, s) {
          final avis = M(M(s.data)['data'])['avis'];
          if (avis == null || n(M(avis)['nombre']) == 0) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Avis des clients', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ResumeAvis(M(avis)),
          ]);
        },
      );
}


// ---------- Tous les produits (« Voir tout » et « Commander ») ----------
class TousLesProduits extends StatefulWidget {
  const TousLesProduits({super.key});
  @override
  State<TousLesProduits> createState() => _TousState();
}

class _TousState extends State<TousLesProduits> {
  static final _cle = CacheApi.cle('/produits', {'par_page': 100, 'tous': 1});
  List<Map<String, dynamic>> items = [];
  String? err;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    final m = CacheApi.immediat(_cle);
    if (m != null) {
      items = L(m['data']);
      loading = false;
    }
    load();
  }

  Future<void> load() async {
    try {
      final tous = <Map<String, dynamic>>[];
      var page = 1, last = 1;
      do {
        final r = await Api.i.get('/produits', {'par_page': 100, 'page': page});
        tous.addAll(L(r['data']));
        last = n(r['last_page']).toInt();
        page++;
      } while (page <= last);
      CacheApi.ecrire(_cle, {'data': tous}, disque: false);
      if (mounted) setState(() { items = tous; err = null; });
    } on ApiError catch (e) {
      if (mounted && items.isEmpty) setState(() => err = e.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(
          title: Text(items.isEmpty ? 'Tous les produits' : 'Tous les produits (${items.length})'),
          actions: const [Padding(padding: EdgeInsets.only(right: 12), child: _BoutonPanier())],
        ),
        body: err != null
            ? ErrV(err!, load)
            : items.isEmpty && loading
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? const Empty('Aucun produit pour le moment')
                    : RefreshIndicator(
                        onRefresh: load,
                        child: GridView.builder(
                          padding: const EdgeInsets.all(16),
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 220, childAspectRatio: .66, crossAxisSpacing: 14, mainAxisSpacing: 18,
                          ),
                          itemCount: items.length,
                          itemBuilder: (_, i) => ProduitCard(items[i]),
                        ),
                      ),
      );
}

// ---------- Codes promo : le « Top 5 du jour » et les codes du client ----------
class CodesPromoScreen extends StatefulWidget {
  const CodesPromoScreen({super.key});
  @override
  State<CodesPromoScreen> createState() => _CodesPromoState();
}

class _CodesPromoState extends State<CodesPromoScreen> {
  Map<String, dynamic>? d;
  String? err;

  @override
  void initState() {
    super.initState();
    if (context.read<Auth>().role == 'client') load();
  }

  Future<void> load() async {
    try {
      final r = M((await Api.i.get('/codes-promo'))['data']);
      if (mounted) setState(() { d = r; err = null; });
    } on ApiError catch (e) {
      if (mounted) setState(() => err = e.message);
    }
  }

  String _date(dynamic v) {
    final p = '${v ?? ''}'.split('T').first.split('-');
    return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : '';
  }

  Widget _puce(String t) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.check_circle, size: 18, color: kVert),
          const SizedBox(width: 8),
          Expanded(child: Text(t)),
        ]),
      );

  @override
  Widget build(BuildContext c) {
    final client = c.watch<Auth>().role == 'client';
    final codes = L(d?['codes']);
    return Scaffold(
      appBar: AppBar(title: const Text('Codes promo')),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            color: kVertClair,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  Icon(Icons.emoji_events, color: kAccent, size: 28),
                  SizedBox(width: 8),
                  Text('Le Top 5 du jour', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 8),
                const Text('Chaque jour, les 5 premiers clients dont la commande payée contient au plus 3 produits gagnent un code promo personnel.'),
                _puce('5 % de réduction sur le total à payer de votre prochaine commande'),
                _puce('Code envoyé par email et par SMS, lié à votre compte'),
                _puce('Valable 30 jours, une seule fois'),
                if (d != null) ...[
                  const SizedBox(height: 10),
                  Text('Places restantes aujourd’hui : ${d!['places_restantes']} sur 5', style: const TextStyle(fontWeight: FontWeight.w700, color: kVertFonce)),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 18),
          if (!client) ...[
            const Text('Connectez-vous pour participer et retrouver vos codes.', textAlign: TextAlign.center),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const LoginScreen())),
              child: const Text('Se connecter / Créer un compte'),
            ),
          ] else ...[
            const Text('Mes codes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            if (err != null)
              Text(err!, style: const TextStyle(color: kRouge))
            else if (d == null)
              const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
            else if (codes.isEmpty)
              const Text('Pas encore de code. Commandez tôt dans la journée (3 produits maximum) pour entrer dans le Top 5 !', style: TextStyle(color: kGris))
            else
              for (final x in codes)
                Card(
                  child: ListTile(
                    leading: Icon(Icons.confirmation_number, color: x['utilisable'] == true ? kAccentFonce : kGris),
                    title: Text('${x['code']}', style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1)),
                    subtitle: Text(x['utilisable'] == true ? '-${n(x['valeur']).toInt()} % · valable jusqu’au ${_date(x['date_fin'])}' : 'Déjà utilisé ou expiré'),
                    trailing: x['utilisable'] == true
                        ? IconButton(
                            tooltip: 'Copier',
                            icon: const Icon(Icons.copy),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: '${x['code']}'));
                              snack(c, 'Code copié : collez-le dans « Code promo » au moment de commander.');
                            },
                          )
                        : null,
                  ),
                ),
          ],
          const SizedBox(height: 16),
          const Text('Vous avez un code ? Saisissez-le dans « Code promo » au moment de valider votre commande.', style: TextStyle(color: kGris)),
        ]),
      ),
    );
  }
}
