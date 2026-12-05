import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'core.dart';
import 'inscription.dart';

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
              const Icon(Icons.lock_outline, size: 48, color: Colors.grey),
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
    final filtre = pmin.text.trim().isNotEmpty || pmax.text.trim().isNotEmpty;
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
        IconButton(icon: Icon(Icons.tune, color: filtre ? Colors.orange : null), tooltip: 'Filtrer par prix', onPressed: filtrer),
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
        SizedBox(
          height: 48,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
            Padding(padding: const EdgeInsets.all(4), child: ChoiceChip(label: const Text('Tous'), selected: cat == null, onSelected: (_) { cat = null; load(true); })),
            for (final k in cats)
              Padding(padding: const EdgeInsets.all(4), child: ChoiceChip(label: Text('${k['libelle']}'), selected: cat == '${k['id']}', onSelected: (_) { cat = '${k['id']}'; load(true); })),
          ]),
        ),
        Expanded(
          child: err != null && items.isEmpty
              ? ErrV(err!, () => load(true))
              : items.isEmpty && loading
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? const Empty('Aucun produit trouvé')
                      : Column(children: [
                          Expanded(
                            child: RefreshIndicator(
                              onRefresh: () => load(true),
                              child: GridView.builder(
                                padding: const EdgeInsets.all(8),
                                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 240, childAspectRatio: 0.68, crossAxisSpacing: 8, mainAxisSpacing: 8),
                                itemCount: items.length,
                                itemBuilder: (_, i) => ProduitCard(items[i]),
                              ),
                            ),
                          ),
                          if (page < last) TextButton(onPressed: loading ? null : () { page++; load(); }, child: const Text('Voir plus')),
                        ]),
        ),
      ]),
    );
  }
}

class ProduitCard extends StatelessWidget {
  final Map<String, dynamic> p;
  const ProduitCard(this.p, {super.key});
  @override
  Widget build(BuildContext c) {
    final opts = L(p['options']);
    final fav = c.watch<Favs>().has(p['id']);
    final prix = opts.isEmpty ? n(p['prix_unitaire']) : opts.map((o) => n(o['prix_unitaire'])).reduce((a, b) => a < b ? a : b);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => ProduitDetail(p))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(child: Img(p['photo_url'], h: double.infinity, w: double.infinity)),
              Positioned(
                top: 4,
                right: 4,
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: Colors.white70,
                  child: IconButton(padding: EdgeInsets.zero, iconSize: 18, icon: Icon(fav ? Icons.favorite : Icons.favorite_border, color: Colors.red), onPressed: () => c.read<Favs>().toggle(c, p))
                ),
              ),
            ]),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 0), child: Text('${p['nom']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold))),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('${M(p['producteur'])['nom_exploitation'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.grey))),
          Row(children: [
            Expanded(child: Padding(padding: const EdgeInsets.only(left: 8), child: Text('${opts.isEmpty ? '' : 'dès '}${fcfa(prix)} / ${p['unite']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)))),
            IconButton(
              icon: const Icon(Icons.add_shopping_cart),
              onPressed: () {
                if (opts.isNotEmpty) {
                  Navigator.push(c, MaterialPageRoute(builder: (_) => ProduitDetail(p)));
                } else {
                  c.read<Cart>().add(p, 1);
                  snack(c, '${p['nom']} ajouté au panier');
                }
              },
            ),
          ]),
        ]),
      ),
    );
  }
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
    return Scaffold(
      appBar: AppBar(title: Text('${p['nom']}'), actions: [
        IconButton(icon: Icon(fav ? Icons.favorite : Icons.favorite_border, color: Colors.red), tooltip: 'Favori', onPressed: () => c.read<Favs>()),
      ]),
      body: ListView(children: [
        Img(p['photo_url'], h: 260, w: double.infinity),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${p['nom']}', style: Theme.of(c).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
            Text('${fcfa(prix)} / ${p['unite']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.green)),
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
           ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.agriculture, color: Colors.green),
              title: Text('${pr['nom_exploitation'] ?? ''}'),
              subtitle: Text('${pr['localisation'] ?? ''}\nVoir la boutique du producteur'),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => BoutiqueProducteur(pr['id']))),
            ),
            if ('${p['description'] ?? ''}'.isNotEmpty) ...[const Text('Description', style: TextStyle(fontWeight: FontWeight.bold)), Text('${p['description']}')],
          ]),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            IconButton.outlined(onPressed: q > 1 ? () => setState(() => q--) : null, icon: const Icon(Icons.remove)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('$q', style: const TextStyle(fontSize: 18))),
            IconButton.outlined(onPressed: q < n(p['stock']) ? () => setState(() => q++) : null, icon: const Icon(Icons.add)),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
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
                        trailing: IconButton(icon: const Icon(Icons.favorite, color: Colors.red), onPressed: () => x.read<Favs>().toggle(x, p)),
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
                              const Icon(Icons.card_giftcard, color: Colors.green),
                              const SizedBox(width: 8),
                              Expanded(child: Text('${pk['nom']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                              Text(fcfa(pk['prix']), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.green)),
                            ]),
                            if ('${pk['description'] ?? ''}'.isNotEmpty) Text('${pk['description']}'),
                            const SizedBox(height: 6),
                            for (final pp in L(pk['produits'])) Text('• ${M(pp['pivot'])['quantite']} × ${pp['nom']}', style: const TextStyle(fontSize: 13)),
                            if (n(pk['valeur_normale']) > n(pk['prix']))
                              Padding(padding: const EdgeInsets.only(top: 4), child: Text('Vous économisez ${fcfa(n(pk['valeur_normale']) - n(pk['prix']))}', style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.w600))),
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
                    leading: const Icon(Icons.card_giftcard, color: Colors.green),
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
  final id = TextEditingController(), pw = TextEditingController();
  bool busy = false;
      void inscription() => Navigator.push(context, MaterialPageRoute(builder: (_) => InscriptionScreen(checkout: widget.checkout, depuisConnexion: true)));
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Connexion')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(children: [
                const Icon(Icons.eco, size: 70, color: Colors.green),
                const Text('Produits Vivriers', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                const SizedBox(height: 24),
                tf(id, 'Email (administrateur : nom)'),
                tf(pw, 'Mot de passe', obscure: true),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            setState(() => busy = true);
                            final ok = await run(c, () => c.read<Auth>().login(id.text.trim(), pw.text));
                            if (!mounted) return;
                            setState(() => busy = false);
                            if (ok) afterAuth(context, widget.checkout);
                          },
                    child: busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Se connecter'),
                  ),
                ),
                 const SizedBox(height: 20),
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.center, children: [
                  const Text('Pas encore de compte ?'),
                  TextButton(onPressed: inscription, child: const Text('Créer un compte', style: TextStyle(fontWeight: FontWeight.bold))),
                ]),
              ]),
            ),
          ),
        ),
      );
}

class RegisterScreen extends StatefulWidget {
  final String role;
  final bool checkout;
  const RegisterScreen(this.role, this.checkout, {super.key});
  @override
  State<RegisterScreen> createState() => _RegState();
}

class _RegState extends State<RegisterScreen> {
  late final Map<String, TextEditingController> k;
  final files = <String, XFile>{};
  bool busy = false;
  static const labels = {
    'prenom': 'Prénom', 'nom': 'Nom', 'email': 'Email', 'telephone': 'Téléphone', 'ville': 'Ville', 'quartier': 'Quartier',
    'repere': 'Adresse détaillée (ex : près du bar Guinness, maison à la peinture bleue)', 'nom_exploitation': 'Nom de l’exploitation',
    'localisation': 'Localisation du dépôt', 'description': 'Description de l’exploitation', 'vehicule': 'Type de véhicule',
    'password': 'Mot de passe (8 car. min)', 'password_confirmation': 'Confirmer le mot de passe',
  };
  static const docLabels = {
    'carte_identite': 'Carte d’identité', 'photo_identite': 'Photo d’identité', 'photo_exploitation': 'Photo de preuve de l’exploitation',
    'carte_producteur': 'Carte de producteur (si possible)', 'papiers_vehicule': 'Papiers du véhicule', 'carte_livreur': 'Carte de livreur (si possible)',
  };
  List<String> get extra => switch (widget.role) {
        'client' => ['ville', 'quartier', 'repere'],
        'producteur' => ['nom_exploitation', 'localisation', 'description'],
        _ => ['vehicule'],
      };
  List<String> get docs => switch (widget.role) {
        'producteur' => ['carte_identite', 'photo_identite', 'photo_exploitation', 'carte_producteur'],
        'livreur' => ['carte_identite', 'photo_identite', 'papiers_vehicule', 'carte_livreur'],
        _ => [],
      };
  @override
  void initState() {
    super.initState();
    k = ctl(['prenom', 'nom', 'email', 'telephone', ...extra, 'password', 'password_confirmation']);
  }

  Future<void> submit() async {
    if (k['password']!.text != k['password_confirmation']!.text) return snack(context, 'Les mots de passe diffèrent', err: true);
    for (final d in docs.where((d) => d != 'carte_producteur' && d != 'carte_livreur')) {
      if (files[d] == null) return snack(context, 'Document manquant : ${docLabels[d]}', err: true);
    }
    setState(() => busy = true);
    String? msg;
    final ok = await run(context, () async => msg = await context.read<Auth>().register({'role': widget.role, for (final e in k.entries) e.key: e.value.text.trim()}, files));
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) {
      final m = ScaffoldMessenger.of(context);
      afterAuth(context, widget.checkout);
      m.showSnackBar(SnackBar(content: Text(msg ?? 'Compte créé'), backgroundColor: Colors.green.shade700));
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: Text('Inscription ${widget.role}')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(children: [
                for (final e in k.entries) tf(e.value, labels[e.key] ?? e.key, obscure: e.key.startsWith('password'), lines: e.key == 'repere' || e.key == 'description' ? 3 : 1, type: e.key == 'telephone' ? TextInputType.phone : null),
                if (docs.isNotEmpty) const Align(alignment: Alignment.centerLeft, child: Text('Documents (vérifiés par l’administrateur)', style: TextStyle(fontWeight: FontWeight.bold))),
                for (final d in docs) PickBox(d, docLabels[d]!, files),
                const SizedBox(height: 8),
                SizedBox(width: double.infinity, height: 48, child: FilledButton(onPressed: busy ? null : submit, child: busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Créer mon compte'))),
              ]),
            ),
          ),
        ),
      );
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
      backgroundColor: refus ? Colors.orange.shade800 : Colors.green.shade700,
      content: Text(refus ? 'Paiement refusé. Réessayez depuis l’onglet Commandes.' : 'Commande enregistrée. Suivez-la dans l’onglet Commandes.'),
    ));
  }

  Widget ligne(String l, String v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(l, style: TextStyle(fontWeight: bold ? FontWeight.bold : null))),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.bold : null, fontSize: bold ? 18 : null, color: color)),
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
              if (promoErr != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(promoErr!, style: const TextStyle(color: Colors.red, fontSize: 12))),
              if (n(e['remise']) > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Code appliqué : ${e['promo'] ?? ''}', style: const TextStyle(color: Colors.green, fontSize: 12))),
              const SizedBox(height: 12),
              ligne('Sous-total', fcfa(e['sous_total'] ?? cart.total)),
              if (n(e['remise']) > 0) ligne('Remise', '- ${fcfa(e['remise'])}', color: Colors.green),
              if (est != null) ligne('Frais de livraison${n(e['nb_commandes']) > 1 ? ' (${e['nb_commandes']} producteurs)' : ''}', n(e['frais']) == 0 ? 'Offerts' : fcfa(e['frais'])),
              if (est == null) const Text('Choisissez une zone pour voir les frais de livraison.', style: TextStyle(fontSize: 12, color: Colors.grey)),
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
              style: TextButton.styleFrom(foregroundColor: Colors.red),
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
                            const CircleAvatar(radius: 26, backgroundColor: Colors.green, child: Icon(Icons.agriculture, color: Colors.white)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${d['nom_exploitation']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                                Row(children: [
                                  const Icon(Icons.location_on, size: 16, color: Colors.red),
                                  const SizedBox(width: 4),
                                  Expanded(child: Text('${d['localisation'] ?? ''}', style: const TextStyle(color: Colors.grey))),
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
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 240, childAspectRatio: 0.68, crossAxisSpacing: 8, mainAxisSpacing: 8),
                      delegate: SliverChildBuilderDelegate((_, i) => ProduitCard(l[i]), childCount: l.length),
                    ),
                  ),
              ]),
            );
          },
        ),
      );
}