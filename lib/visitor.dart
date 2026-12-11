import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core.dart';
import 'inscription.dart';
import 'accueil.dart' show VitrineFlottante;

// ---------- Favoris ----------


class VisiteurHome extends StatelessWidget {
  const VisiteurHome({super.key});
  @override
  Widget build(BuildContext c) {
    final n0 = c.watch<Cart>().count;
    return Shell([
      ('Catalogue', Icons.storefront, const CatalogueTab()),
      ('Packs', Icons.card_giftcard, const PacksTab()),
      ('Panier${n0 > 0 ? ' ($n0)' : ''}', Icons.shopping_cart, const PanierTab()),
      ('Commandes', Icons.receipt_long, const MesCommandes()),
      ('Compte', Icons.person, const CompteTab()),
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
      c.watch<Auth>().user == null ? const NeedLogin('Vous visitez l’application. Connectez-vous ou créez un compte pour commander.') : const ProfilTab();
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

  @override
  void initState() {
    super.initState();
    Api.i.get('/categories').then((r) {
      if (mounted) setState(() => cats = L(r['data']));
    }).catchError((_) {});
    load(true);
  }

  Future<void> load([bool reset = false]) async {
    if (reset) {
      page = 1;
      items = [];
      if (context.read<Auth>().role == 'client') context.read<Favs>().load();
    }
    setState(() {
      loading = true;
      err = null;
    });
    try {
      final r = await Api.i.get('/produits', {
        'q': q.text.trim(), 'categorie_id': cat, 'tri': tri,
        'prix_min': pmin.text.trim(), 'prix_max': pmax.text.trim(), 'page': page,
      });
      if (!mounted) return;
      setState(() {
        items.addAll(L(r['data']));
        last = n(r['last_page']).toInt();
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => err = e.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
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
    return Scaffold(
      appBar: AppBar(title: const Text('Produits locaux'), actions: [
        PopupMenuButton<String>(
          icon: const Icon(Icons.sort),
          tooltip: 'Trier',
          onSelected: (v) { tri = v; load(true); },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'recent', child: Text('Plus récents')),
            PopupMenuItem(value: 'prix_asc', child: Text('Prix croissant')),
            PopupMenuItem(value: 'prix_desc', child: Text('Prix décroissant')),
            PopupMenuItem(value: 'nom', child: Text('Nom A-Z')),
          ],
        ),
        IconButton(icon: const Icon(Icons.tune), tooltip: 'Filtrer par prix', onPressed: filtrer),
        IconButton(
          icon: const Icon(Icons.favorite_border),
          tooltip: 'Mes favoris',
          onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const FavorisScreen())),
        ),
        if (auth.user == null) TextButton(onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const LoginScreen())), child: const Text('Connexion')),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            controller: q,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => load(true),
            decoration: InputDecoration(
              hintText: 'Rechercher un produit...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(icon: const Icon(Icons.clear), onPressed: () { q.clear(); load(true); }),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => load(true),
            child: CustomScrollView(slivers: [
              // Grande bannière qui défile toute seule
              if (cats.isNotEmpty)
                SliverToBoxAdapter(
                  child: _BanniereCategories(cats: cats, onChoisir: (id) { cat = id; load(true); }),
                ),
              // Catégories en ronds
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 112,
                  child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(8, 10, 8, 0), children: [
                    _RondCategorie(nom: 'Tous', image: null, choisi: cat == null, onTap: () { cat = null; load(true); }),
                    for (final k in cats)
                      _RondCategorie(
                        nom: '${k['libelle']}',
                        image: imageCategorie('${k['libelle']}'),
                        choisi: cat == '${k['id']}',
                        onTap: () { cat = '${k['id']}'; load(true); },
                      ),
                  ]),
                ),
              ),
              // Produits
              if (err != null && items.isEmpty)
                SliverFillRemaining(hasScrollBody: false, child: ErrV(err!, () => load(true)))
              else if (items.isEmpty && loading)
                const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
              else if (items.isEmpty)
                const SliverFillRemaining(hasScrollBody: false, child: Empty('Aucun produit trouvé'))
              else ...[
                SliverPadding(
                  padding: const EdgeInsets.all(8),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 200, childAspectRatio: 1, crossAxisSpacing: 4, mainAxisSpacing: 4),
                    itemCount: items.length,
                    itemBuilder: (_, i) => _Apparition(index: i, child: ProduitCard(items[i])),
                  ),
                ),
                if (page < last)
                  SliverToBoxAdapter(
                    child: Center(child: TextButton(onPressed: loading ? null : () { page++; load(); }, child: const Text('Voir plus'))),
                  ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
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
  const ModeleProduit(this.p, {super.key, this.duree = const Duration(milliseconds: 3600), this.ombre = true});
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
    _flot.repeat();
  }

  @override
  void dispose() {
    _flot.dispose();
    super.dispose();
  }

  // Produits dont la photo ne peut pas être détourée (tas de grains, etc.) : médaillon rond.
  Widget _repli(String? photo) => photo == null
      ? const Center(child: Icon(Icons.eco, size: 48))
      : Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: ClipOval(child: _reseau(photo, BoxFit.cover)),
          ),
        );

  Widget _reseau(String url, BoxFit fit, {Widget Function()? erreur}) => Image.network(
        url,
        fit: fit,
        frameBuilder: (_, enfant, frame, sync) =>
            AnimatedOpacity(opacity: frame == null && !sync ? 0 : 1, duration: const Duration(milliseconds: 300), child: enfant),
        errorBuilder: (_, _, _) => erreur?.call() ?? const Center(child: Icon(Icons.eco, size: 48)),
      );

  @override
  Widget build(BuildContext c) {
    final modele = widget.p['photo_modele_url'] as String?;
    final photo = widget.p['photo_url'] as String?;
    final Widget image = modele != null ? _reseau(modele, BoxFit.contain, erreur: () => _repli(photo)) : _repli(photo);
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

class ProduitCard extends StatelessWidget {
  final Map<String, dynamic> p;
  const ProduitCard(this.p, {super.key});
  @override
  Widget build(BuildContext c) => Semantics(
        button: true,
        label: '${p['nom']}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => ouvrirProduit(c, p),
          child: Padding(padding: const EdgeInsets.all(10), child: ModeleProduit(p)),
        ),
      );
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
class _BanniereCategories extends StatefulWidget {
  final List<Map<String, dynamic>> cats;
  final void Function(String id) onChoisir;
  const _BanniereCategories({required this.cats, required this.onChoisir});
  @override
  State<_BanniereCategories> createState() => _BanniereState();
}

class _BanniereState extends State<_BanniereCategories> {
  final ctrl = PageController(viewportFraction: 0.9);
  Timer? t;
  int page = 0;

  List<Map<String, dynamic>> get slides => widget.cats.where((k) => imageCategorie('${k['libelle']}') != null).toList();

  @override
  void initState() {
    super.initState();
    // Toutes les 4 secondes, on passe à l'image suivante
    t = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!ctrl.hasClients || slides.isEmpty) return;
      ctrl.animateToPage((page + 1) % slides.length, duration: const Duration(milliseconds: 700), curve: Curves.easeInOutCubic);
    });
  }

  @override
  void dispose() {
    t?.cancel();
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final s = slides;
    if (s.isEmpty) return const SizedBox.shrink();
    final couleur = Theme.of(c).colorScheme;
    return Column(children: [
      const SizedBox(height: 8),
      SizedBox(
        height: 180,
        child: PageView.builder(
          controller: ctrl,
          itemCount: s.length,
          onPageChanged: (i) => setState(() => page = i),
          itemBuilder: (c, i) => AnimatedBuilder(
            animation: ctrl,
            // Les images sur les côtés sont un peu plus petites
            builder: (c, enfant) {
              final pos = ctrl.position.haveDimensions ? (ctrl.page ?? 0) : page.toDouble();
              final d = (pos - i).abs().clamp(0.0, 1.0);
              return Transform.scale(scale: 1 - d * 0.08, child: enfant);
            },
            child: _Diapo(
              nom: '${s[i]['libelle']}',
              image: imageCategorie('${s[i]['libelle']}')!,
              actif: i == page,
              onTap: () => widget.onChoisir('${s[i]['id']}'),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      // Petits points sous la bannière
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < s.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            height: 8,
            width: i == page ? 22 : 8,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              color: i == page ? couleur.primary : couleur.outlineVariant,
            ),
          ),
      ]),
    ]);
  }
}

class _Diapo extends StatelessWidget {
  final String nom, image;
  final bool actif;
  final VoidCallback onTap;
  const _Diapo({required this.nom, required this.image, required this.actif, required this.onTap});

  @override
  Widget build(BuildContext c) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: GestureDetector(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Stack(fit: StackFit.expand, children: [
              // L'image zoome doucement quand elle est affichée
              AnimatedScale(
                scale: actif ? 1.12 : 1.0,
                duration: const Duration(seconds: 4),
                curve: Curves.easeOut,
                child: Image.asset(image, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Center(child: Icon(Icons.eco, size: 48))),
              ),
              // Voile sombre en bas pour lire le texte
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xAA000000)]),
                ),
              ),
              Positioned(
                left: 18,
                right: 18,
                bottom: 16,
                child: AnimatedSlide(
                  offset: actif ? Offset.zero : const Offset(0, 0.4),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: actif ? 1 : 0,
                    duration: const Duration(milliseconds: 600),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(nom, style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 24, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      const Text('Découvrir  →', style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 14)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
}

// ---------- Catégorie en rond (s'agrandit quand on la choisit) ----------
class _RondCategorie extends StatelessWidget {
  final String nom;
  final String? image;
  final bool choisi;
  final VoidCallback onTap;
  const _RondCategorie({required this.nom, required this.image, required this.choisi, required this.onTap});

  @override
  Widget build(BuildContext c) {
    final couleur = Theme.of(c).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 84,
        child: Column(children: [
          AnimatedScale(
            scale: choisi ? 1.1 : 1.0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: choisi ? couleur.primary : couleur.outlineVariant, width: choisi ? 2.5 : 1),
              ),
              child: ClipOval(
                child: SizedBox(
                  width: 60,
                  height: 60,
                  child: image == null
                      ? ColoredBox(color: couleur.surfaceContainerHighest, child: const Icon(Icons.apps, size: 28))
                      : Image.asset(image!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.eco)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            nom,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, fontWeight: choisi ? FontWeight.bold : FontWeight.normal),
          ),
        ]),
      ),
    );
  }
}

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
  static const orange = Color(0xFFF26B1D);
  int q = 1;
  Map<String, dynamic>? sel;
  @override
  void initState() {
    super.initState();
    final o = L(widget.p['options']);
    if (o.isNotEmpty) sel = o.first;
  }

  @override
  Widget build(BuildContext c) {
    final p = widget.p, pr = M(p['producteur']), opts = L(p['options']);
    final prix = sel != null ? n(sel!['prix_unitaire']) : n(p['prix_unitaire']);
    final fav = c.watch<Favs>().has(p['id']);
    final connecte = c.watch<Auth>().user != null;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: Icon(fav ? Icons.favorite : Icons.favorite_border), tooltip: 'Favori', onPressed: () => c.read<Favs>().toggle(c, p)),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFF8B3D), orange]),
        ),
        child: Column(children: [
          // Le modèle, en grand, sur le fond orange
          Expanded(
            flex: 5,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(36, 56, 36, 12),
                child: ModeleProduit(p, duree: const Duration(milliseconds: 4500)),
              ),
            ),
          ),
          // Les informations : visibles seulement ici, sur la courbe blanche
          Expanded(
            flex: 6,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Theme.of(c).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.elliptical(260, 44)),
              ),
              child: Column(children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 30, 20, 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${p['nom']}', style: Theme.of(c).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text('${fcfa(prix)} / ${p['unite']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: orange)),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [Chip(label: Text('${M(p['categorie'])['libelle'] ?? ''}')), Chip(label: Text('${p['stock']} ${p['unite']} en stock'))]),
                      if (opts.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const Text('Choisissez une option', style: TextStyle(fontWeight: FontWeight.bold)),
                        Wrap(spacing: 8, children: [
                          for (final o in opts)
                            ChoiceChip(
                              label: Text('${o['libelle']} • ${fcfa(o['prix_unitaire'])}'),
                              selected: sel != null && sel!['id'] == o['id'],
                              onSelected: (_) => setState(() => sel = o),
                            ),
                        ]),
                      ],
                      const Divider(),
                      // La boutique du producteur est réservée aux utilisateurs connectés.
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.agriculture),
                        title: Text('${pr['nom_exploitation'] ?? ''}'),
                        subtitle: Text(connecte
                            ? '${pr['localisation'] ?? ''}\nVoir la boutique du producteur'
                            : '${pr['localisation'] ?? ''}\nConnectez-vous pour voir sa boutique'),
                        isThreeLine: true,
                        trailing: Icon(connecte ? Icons.chevron_right : Icons.lock_outline),
                        onTap: () => connecte
                            ? Navigator.push(c, MaterialPageRoute(builder: (_) => BoutiqueProducteur(pr['id'])))
                            : demanderCompte(c, 'Créez un compte ou connectez-vous pour découvrir la boutique de ${pr['nom_exploitation'] ?? 'ce producteur'} et tous ses produits.'),
                      ),
                      if ('${p['description'] ?? ''}'.isNotEmpty) ...[const Text('Description', style: TextStyle(fontWeight: FontWeight.bold)), Text('${p['description']}')],
                    ]),
                  ),
                ),
                // Quantité + panier : toujours accessibles en bas
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: Row(children: [
                      IconButton.outlined(onPressed: q > 1 ? () => setState(() => q--) : null, icon: const Icon(Icons.remove)),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('$q', style: const TextStyle(fontSize: 18))),
                      IconButton.outlined(onPressed: q < n(p['stock']) ? () => setState(() => q++) : null, icon: const Icon(Icons.add)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48)),
                          icon: const Icon(Icons.add_shopping_cart),
                          label: Text('Ajouter • ${fcfa(prix * q)}'),
                          onPressed: () {
                            c.read<Cart>().add(p, q, option: sel);
                            snack(c, 'Ajouté au panier');
                          },
                        ),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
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

// ---------- Fenêtre « compte requis » pour les visiteurs ----------
/// Propose au visiteur de se connecter ou de créer un compte.
Future<void> demanderCompte(BuildContext c, String message) => showDialog(
      context: c,
      builder: (x) => AlertDialog(
        icon: const Icon(Icons.lock_outline, size: 36),
        title: const Text('Compte requis', textAlign: TextAlign.center),
        content: Text(message, textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowDirection: VerticalDirection.up,
        actions: [
          TextButton(onPressed: () => Navigator.pop(x), child: const Text('Plus tard')),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(x);
              Navigator.push(c, MaterialPageRoute(builder: (_) => const LoginScreen()));
            },
            child: const Text('Se connecter'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(x);
              Navigator.push(c, MaterialPageRoute(builder: (_) => const InscriptionScreen()));
            },
            child: const Text('Créer un compte'),
          ),
        ],
      ),
    );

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
  static const _vert = Color(0xFF2E7D32);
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
            hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: compact ? 13 : 15),
            filled: true,
            fillColor: const Color(0xFFF5F7F6),
            isDense: compact,
            contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: compact ? 12 : 16),
            suffixIcon: suffix,
            suffixIconConstraints: compact ? const BoxConstraints(minWidth: 40, minHeight: 40) : null,
            enabledBorder: bord(Colors.grey.shade300),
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
      const Text('🌱  100 % producteurs locaux', textAlign: TextAlign.center, style: TextStyle(fontSize: 13)),
      SizedBox(height: compact ? 8 : 12),
      Text('Bon retour\nparmi nous.',
          textAlign: TextAlign.center, style: TextStyle(fontSize: large ? 44 : 26, fontWeight: FontWeight.w800, height: 1.1)),
      SizedBox(height: compact ? 8 : 10),
      Text('Connectez-vous pour commander vos produits frais et suivre vos livraisons.',
          textAlign: TextAlign.center, style: TextStyle(fontSize: compact ? 13 : 15, color: Colors.grey.shade700, height: 1.4)),
      SizedBox(height: compact ? 20 : 28),
      _champ('Adresse e-mail', id, compact: compact, hint: 'exemple@gmail.com (administrateur : nom)', type: TextInputType.emailAddress, action: TextInputAction.next),
      _champ('Mot de passe', pw,
          compact: compact,
          masque: cache,
          action: TextInputAction.done,
          valider: busy ? null : connexion,
          suffix: IconButton(
            icon: Icon(cache ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: compact ? 20 : 24),
            onPressed: () => setState(() => cache = !cache),
          )),
      const SizedBox(height: 6),
      SizedBox(
        width: double.infinity,
        height: compact ? 46 : 52,
        child: FilledButton(
          onPressed: busy ? null : connexion,
          style: FilledButton.styleFrom(
            backgroundColor: _vert,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
      SizedBox(height: compact ? 10 : 18),
      const Wrap(alignment: WrapAlignment.center, spacing: 18, runSpacing: 8, children: [
        _BadgeLogin(Icons.phone_android, 'Airtel & Moov Money'),
        _BadgeLogin(Icons.payments_outlined, 'Paiement à la livraison'),
        _BadgeLogin(Icons.local_shipping_outlined, 'Suivi en temps réel'),
      ]),
    ]);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        titleSpacing: 0,
        title: const Row(children: [
          Icon(Icons.eco, size: 24),
          SizedBox(width: 8),
          Text('Produits Vivriers', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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

class _BadgeLogin extends StatelessWidget {
  final IconData icon;
  final String texte;
  const _BadgeLogin(this.icon, this.texte);
  @override
  Widget build(BuildContext c) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18),
        const SizedBox(width: 6),
        Text(texte, style: const TextStyle(fontSize: 13)),
      ]);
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
              DropdownMenuItem(value: '${z['id']}', child: Text('${z['nom']} (${fcfa(n(z['frais']))})'))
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
              if (mode == 'AIRTEL_MONEY' || mode == 'MOOV_MONEY') tf(tel, 'Numéro de paiement (simulation : refusé si fini par 000)', type: TextInputType.phone),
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
      body: CmdList('/commandes', const {'': 'Toutes', 'EN_ATTENTE_PAIEMENT': 'À payer', 'PAYEE': 'Payées', 'EN_PREPARATION': 'Préparation', 'EN_LIVRAISON': 'En livraison', 'LIVREE': 'Livrées', 'ANNULEE': 'Annulées'}, (m) => ClientCmd(m['id']), (m) => '${M(m['producteur'])['nom_exploitation'] ?? ''}'),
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
  Widget build(BuildContext c) => CmdDetail('/commandes/$id/suivi', 'Commande #$id', (x, d, re) {
        final s = d['statut'];
        return [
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
                          Chip(avatar: const Icon(Icons.eco, size: 16), label: Text('${d['nb_produits']} produit(s) en ligne')),
                        ]),
                      ),
                    ),
                  ),
                ),
                if (l.isEmpty)
                  const SliverToBoxAdapter(child: Empty('Aucun produit disponible pour le moment'))
                else
                  SliverPadding(
                    padding: const EdgeInsets.all(8),
                    sliver: SliverGrid(
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 200, childAspectRatio: 1, crossAxisSpacing: 4, mainAxisSpacing: 4),
                      delegate: SliverChildBuilderDelegate((_, i) => ProduitCard(l[i]), childCount: l.length),
                    ),
                  ),
              ]),
            );
          },
        ),
      );
}