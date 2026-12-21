import 'dart:async';
import 'package:flutter/material.dart';
import 'core.dart';
import 'suivi.dart';
import 'admin.dart';

num? parseNum(String s) => s.trim().isEmpty ? null : num.tryParse(s.trim().replaceAll(' ', '').replaceAll(',', '.'));
String numStr(dynamic v) => n(v) == n(v).roundToDouble() ? '${n(v).round()}' : '${n(v)}';

Future<Map<String, String>?> formDialog(BuildContext c, String title, Map<String, String> champs, [Map<String, String> init = const {}]) {
  final k = {for (final e in champs.keys) e: TextEditingController(text: init[e] ?? '')};
  return showDialog<Map<String, String>>(
    context: c,
    builder: (x) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [for (final e in champs.entries) TextField(controller: k[e.key], decoration: InputDecoration(labelText: e.value))]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(x), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(x, {for (final e in k.entries) e.key: e.value.text.trim()}), child: const Text('Enregistrer')),
      ],
    ),
  );
}

// ---------- Tableau de bord analytique (temps réel) ----------
// Les chiffres se mettent à jour tout seuls toutes les 5 secondes.
// Chaque carte ouvre la liste correspondante ; au retour, les chiffres sont rechargés.
class DashboardPro extends StatefulWidget {
  const DashboardPro({super.key});
  @override
  State<DashboardPro> createState() => _DPState();
}

class _DPState extends State<DashboardPro> {
  Map<String, dynamic>? d;
  String? err;
  Timer? t;
  @override
  void initState() {
    super.initState();
    load();
    t = Timer.periodic(const Duration(seconds: 5), (_) => load(true));
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> load([bool silent = false]) async {
    try {
      final r = await Api.i.get('/admin/dashboard');
      if (mounted) setState(() { d = M(r['data']); err = null; });
    } on ApiError catch (e) {
      if (mounted && !silent) setState(() => err = e.message);
    }
  }

  /// Ouvre un écran puis recharge les chiffres au retour.
  VoidCallback ouvrir(BuildContext c, Widget page) => () async {
        await Navigator.push(c, MaterialPageRoute(builder: (_) => page));
        load(true);
      };

  @override
  Widget build(BuildContext c) {
    final x = d;
    return Scaffold(
      appBar: AppBar(title: const Text('Tableau de bord')),
      body: x == null
          ? (err != null ? ErrV(err!, () => load()) : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(padding: const EdgeInsets.all(12), children: [
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: MediaQuery.of(c).size.width > 700 ? 4 : 2,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 1.4,
                  children: [
                    Kpi('Abonnements du mois', fcfa(x['abonnements_mois']), Icons.workspace_premium, onTap: ouvrir(c, const FinancesScreen())),
                    Kpi('Abonnements (total)', fcfa(x['abonnements_total']), Icons.savings, onTap: ouvrir(c, const FinancesScreen())),
                    Kpi('Ventes du jour', fcfa(x['ca_jour']), Icons.today, onTap: ouvrir(c, const FinancesScreen())),
                    Kpi('Ventes du mois', fcfa(x['ca_mois']), Icons.calendar_month, onTap: ouvrir(c, const FinancesScreen())),
                    Kpi('Ventes (total)', fcfa(x['chiffre_affaires']), Icons.payments, onTap: ouvrir(c, const FinancesScreen())),
                    Kpi('Panier moyen', fcfa(x['panier_moyen']), Icons.shopping_basket, onTap: ouvrir(c, const FinancesScreen())),
                    Kpi('Taux de livraison réussie', '${x['taux_livraison']} %', Icons.verified, onTap: ouvrir(c, const AdminCommandes(statut: 'LIVREE'))),
                    Kpi('Commandes en cours', '${M(x['commandes'])['en_cours']}', Icons.pending_actions, onTap: ouvrir(c, const AdminCommandes())),
                    Kpi('Livraisons à attribuer', '${x['a_attribuer']}', Icons.assignment_late, onTap: ouvrir(c, const AdminCommandes(statut: 'PRETE_A_LIVRER'))),
                    Kpi('Livreurs disponibles', '${x['livreurs_disponibles']}', Icons.two_wheeler, onTap: ouvrir(c, const Validation(onglet: 1, statut: 'VALIDE'))),
                    Kpi('Demandes de pack', '${x['demandes_pack'] ?? 0}', Icons.card_giftcard, onTap: ouvrir(c, const PacksScreen())),
                    Kpi('Produits à contrôler', '${x['produits_a_moderer']}', Icons.fact_check, onTap: ouvrir(c, const ModerationProduits())),
                    Kpi('Producteurs à valider', '${x['producteurs_a_valider']}', Icons.hourglass_top, onTap: ouvrir(c, const Validation())),
                    Kpi('Livreurs à valider', '${x['livreurs_a_valider']}', Icons.hourglass_bottom, onTap: ouvrir(c, const Validation(onglet: 1))),
                    Kpi('Commandes (total)', '${M(x['commandes'])['total']}', Icons.receipt_long, onTap: ouvrir(c, const AdminCommandes())),
                    Kpi('Livrées', '${M(x['commandes'])['livrees']}', Icons.check_circle, onTap: ouvrir(c, const AdminCommandes(statut: 'LIVREE'))),
                    Kpi('Échouées', '${M(x['commandes'])['echouees']}', Icons.warning, onTap: ouvrir(c, const AdminCommandes(statut: 'ECHOUEE'))),
                    Kpi('Clients', '${M(x['utilisateurs'])['clients']}', Icons.person, onTap: ouvrir(c, const Users(role: 'client'))),
                    Kpi('Producteurs', '${M(x['utilisateurs'])['producteurs']}', Icons.agriculture, onTap: ouvrir(c, const Users(role: 'producteur'))),
                    Kpi('Livreurs', '${M(x['utilisateurs'])['livreurs']}', Icons.badge, onTap: ouvrir(c, const Users(role: 'livreur'))),
                    Kpi('Produits', '${x['produits']}', Icons.inventory_2_outlined, onTap: ouvrir(c, const ModerationProduits(statut: 'VALIDE'))),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('Produits les plus vendus', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                if (L(x['top_produits']).isEmpty) const Empty('Aucune vente pour le moment'),
                for (final p in L(x['top_produits']))
                  ListTile(
                    title: Text('${p['nom_produit']}'),
                    subtitle: Text('${p['quantite']} vendus'),
                    trailing: Text(fcfa(p['ca'])),
                    onTap: ouvrir(c, const ModerationProduits(statut: 'VALIDE')),
                  ),
              ]),
            ),
    );
  }
}

// ---------- Menu Plus ----------
class PlusPro extends StatelessWidget {
  const PlusPro({super.key});
  @override
  Widget build(BuildContext c) {
    Widget t(IconData i, String s, Widget p) => ListTile(leading: Icon(i), title: Text(s), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => p)));
    return Scaffold(
      appBar: AppBar(leading: backBtn(c), title: const Text('Gestion')),
      body: ListView(children: [
        t(Icons.currency_exchange, 'Remboursements et réclamations', const RemboursementsScreen()),
        t(Icons.workspace_premium, 'Abonnements et portefeuilles', const FinancesScreen()),
        t(Icons.fact_check, 'Contrôle des produits', const ModerationProduits()),
        t(Icons.map, 'Zones et tarifs de livraison', const ZonesScreen()),
        t(Icons.local_offer, 'Codes promo', const PromosScreen()),
        t(Icons.card_giftcard, 'Paniers thématiques (packs)', const PacksScreen()),
        t(Icons.account_balance_wallet, 'Suivi financier', const FinancesScreen()),
        t(Icons.category, 'Catégories de produits', const Categories()),
        t(Icons.people, 'Tous les utilisateurs', const Users()),
        t(Icons.person, 'Mon compte / Déconnexion', const ProfilTab()),
      ]),
    );
  }
}

// ---------- Contrôle des produits ----------
class ModerationProduits extends StatefulWidget {
  /// Filtre ouvert au départ : EN_ATTENTE, VALIDE ou REJETE.
  final String statut;
  const ModerationProduits({super.key, this.statut = 'EN_ATTENTE'});
  @override
  State<ModerationProduits> createState() => _ModState();
}

class _ModState extends State<ModerationProduits> {
  late String s = widget.statut;
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Contrôle des produits')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'EN_ATTENTE', label: Text('À contrôler')), ButtonSegment(value: 'VALIDE', label: Text('En ligne')), ButtonSegment(value: 'REJETE', label: Text('Rejetés'))],
              selected: {s},
              onSelectionChanged: (v) => setState(() => s = v.first),
            ),
          ),
          Expanded(
            child: AsyncV<List<Map<String, dynamic>>>(
              key: ValueKey(s),
              loader: () async => L((await Api.i.get('/admin/produits', {'statut': s}))['data']),
              builder: (x, l, re) => RefreshIndicator(
                onRefresh: re,
                child: l.isEmpty
                    ? ListView(children: const [Empty('Aucun produit')])
                    : ListView(padding: const EdgeInsets.all(8), children: [
                        for (final p in l)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  ClipRRect(borderRadius: BorderRadius.circular(8), child: Img(p['photo_url'], h: 90, w: 90)),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text('${p['nom']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                                      Text('${fcfa(p['prix_unitaire'])} / ${p['unite']} • stock ${p['stock']}'),
                                      Text('${M(p['categorie'])['libelle'] ?? ''} — ${M(p['producteur'])['nom_exploitation'] ?? ''}', style: const TextStyle(fontSize: 12)),
                                      if ('${p['description'] ?? ''}'.isNotEmpty) Text('${p['description']}', maxLines: 3, overflow: TextOverflow.ellipsis),
                                      for (final o in L(p['options'])) Text('• ${o['libelle']} : ${fcfa(o['prix_unitaire'])}', style: const TextStyle(fontSize: 12)),
                                      if (p['motif_rejet'] != null) Text('Motif : ${p['motif_rejet']}', style: const TextStyle(fontSize: 12)),
                                    ]),
                                  ),
                                ]),
                                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                                  if (s != 'REJETE')
                                    TextButton(
                                      onPressed: () async {
                                        final m = await askText(x, 'Motif du rejet', label: 'Ex : photo floue, prix incohérent');
                                        if (m != null && m.isNotEmpty && x.mounted) await call(x, () => Api.i.post('/admin/produits/${p['id']}/rejeter', {'motif': m}), re, 'Produit rejeté');
                                      },
                                      child: const Text('Rejeter'),
                                    ),
                                  if (s != 'VALIDE') FilledButton(onPressed: () => call(x, () => Api.i.post('/admin/produits/${p['id']}/valider', {}), re, 'Produit mis en ligne'), child: const Text('Valider')),
                                ]),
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

// ---------- Zones de livraison ----------
class ZonesScreen extends StatefulWidget {
  const ZonesScreen({super.key});
  @override
  State<ZonesScreen> createState() => _ZonesState();
}

class _ZonesState extends State<ZonesScreen> {
  int r = 0;
  Future<void> save(Map<String, dynamic>? z) async {
    final v = await formDialog(
      context,
      z == null ? 'Nouvelle zone' : 'Modifier la zone',
      {
        'nom': 'Nom du quartier / de la ville',
        'frais': 'Frais de livraison en moto (FCFA)',
        'vehicule': 'Prix d’un tour en véhicule, commandes en gros (FCFA, 5 000 minimum)',
        'seuil': 'Livraison gratuite dès (FCFA, facultatif)',
        'delai': 'Délai de livraison en heures (facultatif, ex : 48 pour une province)',
      },
      z == null
          ? {}
          : {
              'nom': '${z['nom']}',
              'frais': numStr(z['frais']),
              'vehicule': z['frais_vehicule'] == null ? '5000' : numStr(z['frais_vehicule']),
              'seuil': z['seuil_gratuit'] == null ? '' : numStr(z['seuil_gratuit']),
              'delai': z['delai_heures'] == null ? '' : '${z['delai_heures']}',
            },
    );
    if (v == null || !mounted) return;
    final frais = parseNum(v['frais']!);
    if (v['nom']!.isEmpty || frais == null) return snack(context, 'Nom et frais valides requis', err: true);
    final delai = int.tryParse(v['delai']!.trim());
    final fv = parseNum(v['vehicule'] ?? '');
    if (fv != null && fv < 5000) return snack(context, 'Le tour en véhicule coûte au moins 5 000 FCFA', err: true);
    final body = <String, dynamic>{'nom': v['nom'], 'frais': frais, 'frais_vehicule': ?fv, 'seuil_gratuit': parseNum(v['seuil']!), 'delai_heures': delai, 'province': (delai ?? 0) >= 24};
    final ok = await run(context, () => z == null ? Api.i.post('/admin/zones', body) : Api.i.put('/admin/zones/${z['id']}', body), ok: 'Zone enregistrée');
    if (ok && mounted) setState(() => r++);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Zones de livraison')),
        floatingActionButton: FloatingActionButton.extended(icon: const Icon(Icons.add), label: const Text('Nouvelle zone'), onPressed: () => save(null)),
        body: AsyncV<List<Map<String, dynamic>>>(
          key: ValueKey(r),
          loader: () async => L((await Api.i.get('/admin/zones'))['data']),
          builder: (x, l, re) => RefreshIndicator(
            onRefresh: re,
            child: l.isEmpty
                ? ListView(children: const [Empty('Aucune zone')])
                : ListView(padding: const EdgeInsets.only(bottom: 80), children: [
                    for (final z in l)
                      ListTile(
                        leading: const Icon(Icons.location_on),
                        title: Text('${z['nom']}'),
                        subtitle: Text('Moto : ${fcfa(z['frais'])} · véhicule : ${fcfa(z['frais_vehicule'] ?? 5000)} / tour${z['delai_heures'] != null ? ' · délai ~${z['delai_heures']} h' : ''}${z['seuil_gratuit'] != null ? '\nGratuit dès ${fcfa(z['seuil_gratuit'])}' : ''}'),
                        isThreeLine: z['seuil_gratuit'] != null,
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Switch(value: z['actif'] == true, onChanged: (v) => call(x, () => Api.i.put('/admin/zones/${z['id']}', {'actif': v}), re, v ? 'Zone activée' : 'Zone désactivée')),
                          IconButton(icon: const Icon(Icons.edit), onPressed: () => save(z)),
                          IconButton(
                            icon: const Icon(Icons.delete),
                            onPressed: () async {
                              if (await confirm(x, 'Supprimer « ${z['nom']} » ?') && x.mounted) await call(x, () => Api.i.delete('/admin/zones/${z['id']}'), re, 'Zone supprimée');
                            },
                          ),
                        ]),
                      ),
                  ]),
          ),
        ),
      );
}

// ---------- Codes promo ----------
class PromosScreen extends StatefulWidget {
  const PromosScreen({super.key});
  @override
  State<PromosScreen> createState() => _PromosState();
}

class _PromosState extends State<PromosScreen> {
  int r = 0;
  static const types = {'POURCENTAGE': 'Pourcentage (%)', 'MONTANT': 'Montant fixe (FCFA)', 'LIVRAISON_GRATUITE': 'Livraison gratuite'};

  Future<void> save(Map<String, dynamic>? p) async {
    final k = ctl(['code', 'valeur', 'montant_min', 'date_fin', 'usage_max']);
    if (p != null) {
      k['code']!.text = '${p['code']}';
      k['valeur']!.text = numStr(p['valeur']);
      k['montant_min']!.text = numStr(p['montant_min']);
      k['date_fin']!.text = p['date_fin'] == null ? '' : '${p['date_fin']}'.substring(0, 10);
      k['usage_max']!.text = p['usage_max'] == null ? '' : '${p['usage_max']}';
    }
    var type = '${p?['type'] ?? 'POURCENTAGE'}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => StatefulBuilder(
        builder: (x, set) => AlertDialog(
          title: Text(p == null ? 'Nouveau code promo' : 'Modifier le code'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: k['code'], textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Code (ex : BIENVENUE)')),
              DropdownButton<String>(isExpanded: true, value: type, items: [for (final e in types.entries) DropdownMenuItem(value: e.key, child: Text(e.value))], onChanged: (v) => set(() => type = v!)),
              if (type != 'LIVRAISON_GRATUITE') TextField(controller: k['valeur'], keyboardType: TextInputType.number, decoration: InputDecoration(labelText: type == 'POURCENTAGE' ? 'Réduction (%)' : 'Réduction (FCFA)')),
              TextField(controller: k['montant_min'], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Achat minimum (FCFA, facultatif)')),
              TextField(controller: k['date_fin'], decoration: const InputDecoration(labelText: 'Valable jusqu’au (AAAA-MM-JJ, facultatif)')),
              TextField(controller: k['usage_max'], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Utilisations maximum (facultatif)')),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Enregistrer'))],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final code = k['code']!.text.trim();
    if (code.isEmpty) return snack(context, 'Code requis', err: true);
    final body = <String, dynamic>{
      'code': code,
      'type': type,
      'valeur': type == 'LIVRAISON_GRATUITE' ? 0 : (parseNum(k['valeur']!.text) ?? 0),
      'montant_min': parseNum(k['montant_min']!.text) ?? 0,
      'date_fin': k['date_fin']!.text.trim().isEmpty ? null : k['date_fin']!.text.trim(),
      'usage_max': int.tryParse(k['usage_max']!.text.trim()),
    };
    final done = await run(context, () => p == null ? Api.i.post('/admin/promos', body) : Api.i.put('/admin/promos/${p['id']}', body), ok: 'Code enregistré');
    if (done && mounted) setState(() => r++);
  }

  String detail(Map<String, dynamic> p) {
    final t = switch (p['type']) { 'POURCENTAGE' => '${numStr(p['valeur'])} % de réduction', 'MONTANT' => '${fcfa(p['valeur'])} de réduction', _ => 'Livraison gratuite' };
    return '$t${n(p['montant_min']) > 0 ? ' • dès ${fcfa(p['montant_min'])}' : ''}'
        '${p['date_fin'] != null ? '\nJusqu’au ${'${p['date_fin']}'.substring(0, 10)}' : ''}'
        '\nUtilisé ${p['usage_count']}${p['usage_max'] != null ? ' / ${p['usage_max']}' : ''} fois';
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Codes promo')),
        floatingActionButton: FloatingActionButton.extended(icon: const Icon(Icons.add), label: const Text('Nouveau code'), onPressed: () => save(null)),
        body: AsyncV<List<Map<String, dynamic>>>(
          key: ValueKey(r),
          loader: () async => L((await Api.i.get('/admin/promos'))['data']),
          builder: (x, l, re) => RefreshIndicator(
            onRefresh: re,
            child: l.isEmpty
                ? ListView(children: const [Empty('Aucun code promo')])
                : ListView(padding: const EdgeInsets.only(bottom: 80), children: [
                    for (final p in l)
                      ListTile(
                        leading: const Icon(Icons.local_offer),
                        title: Text('${p['code']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(detail(p)),
                        isThreeLine: true,
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Switch(value: p['actif'] == true, onChanged: (v) => call(x, () => Api.i.put('/admin/promos/${p['id']}', {'actif': v}), re, v ? 'Code activé' : 'Code désactivé')),
                          IconButton(icon: const Icon(Icons.edit), onPressed: () => save(p)),
                          IconButton(
                            icon: const Icon(Icons.delete),
                            onPressed: () async {
                              if (await confirm(x, 'Supprimer le code « ${p['code']} » ?') && x.mounted) await call(x, () => Api.i.delete('/admin/promos/${p['id']}'), re, 'Code supprimé');
                            },
                          ),
                        ]),
                      ),
                  ]),
          ),
        ),
      );
}

// ---------- Packs (paniers thématiques) ----------
class PacksScreen extends StatefulWidget {
  const PacksScreen({super.key});
  @override
  State<PacksScreen> createState() => _PacksState();
}

class _PacksState extends State<PacksScreen> {
  int r = 0;
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Paniers thématiques')),
        floatingActionButton: FloatingActionButton.extended(
          icon: const Icon(Icons.add),
          label: const Text('Nouveau pack'),
          onPressed: () async {
            if (await Navigator.push<bool>(c, MaterialPageRoute(builder: (_) => const PackForm())) == true) setState(() => r++);
          },
        ),
        body: AsyncV<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)>(
          key: ValueKey(r),
          loader: () async => (L((await Api.i.get('/admin/packs'))['data']), L((await Api.i.get('/admin/demandes-pack'))['data'])),
          builder: (x, res, re) {
            final (l, demandes) = res;
            return RefreshIndicator(
            onRefresh: re,
            child: l.isEmpty && demandes.isEmpty
                ? ListView(children: const [Empty('Aucun pack.\nAssemblez plusieurs produits à prix fixe (ex : panier étudiant).')])
                : ListView(padding: const EdgeInsets.fromLTRB(8, 8, 8, 80), children: [
                    // Demandes envoyées par les producteurs : l'admin crée le pack ou refuse
                    if (demandes.isNotEmpty) ...[
                      const Padding(padding: EdgeInsets.fromLTRB(4, 4, 4, 6), child: Text('Demandes des producteurs', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                      for (final dm in demandes)
                        Card(
                          color: kAccentClair,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('« ${dm['nom']} » · ${dm['nom_exploitation'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                              for (final pp in L(dm['produits'])) Text('• ${pp['quantite']} × ${pp['nom']} (${fcfa(pp['prix_unitaire'])} / ${pp['unite']})', style: const TextStyle(fontSize: 13)),
                              if (dm['prix_propose'] != null) Text('Prix proposé : ${fcfa(dm['prix_propose'])}', style: const TextStyle(fontSize: 13)),
                              if ('${dm['message'] ?? ''}'.isNotEmpty) Text('Message : ${dm['message']}', style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic)),
                              const SizedBox(height: 8),
                              Row(children: [
                                FilledButton.icon(
                                  icon: const Icon(Icons.check),
                                  label: const Text('Créer le pack'),
                                  onPressed: () async {
                                    if (await Navigator.push<bool>(x, MaterialPageRoute(builder: (_) => PackForm(demande: dm))) == true) re();
                                  },
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () async {
                                    final m = await askText(x, 'Pourquoi refuser ?', label: 'Réponse au producteur');
                                    if (m != null && m.isNotEmpty && x.mounted) await call(x, () => Api.i.post('/admin/demandes-pack/${dm['id_demande']}/refuser', {'reponse': m}), re, 'Demande refusée');
                                  },
                                  child: const Text('Refuser'),
                                ),
                              ]),
                            ]),
                          ),
                        ),
                      const Padding(padding: EdgeInsets.fromLTRB(4, 12, 4, 6), child: Text('Packs en ligne', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                    ],
                    for (final pk in l)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(child: Text('${pk['nom']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                              Text(fcfa(pk['prix']), style: const TextStyle(fontWeight: FontWeight.bold)),
                            ]),
                            for (final pp in L(pk['produits'])) Text('• ${M(pp['pivot'])['quantite']} × ${pp['nom']}', style: const TextStyle(fontSize: 13)),
                            Text('Valeur normale : ${fcfa(pk['valeur_normale'])}', style: const TextStyle(fontSize: 12)),
                            Row(children: [
                              const Text('Visible'),
                              Switch(value: pk['actif'] == true, onChanged: (v) => call(x, () => Api.i.put('/admin/packs/${pk['id']}', {'actif': v}), re, v ? 'Pack affiché' : 'Pack masqué')),
                              const Spacer(),
                              IconButton(
                                icon: const Icon(Icons.edit),
                                onPressed: () async {
                                  if (await Navigator.push<bool>(x, MaterialPageRoute(builder: (_) => PackForm(pack: pk))) == true) re();
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete),
                                onPressed: () async {
                                  if (await confirm(x, 'Supprimer ce pack ?') && x.mounted) await call(x, () => Api.i.delete('/admin/packs/${pk['id']}'), re, 'Pack supprimé');
                                },
                              ),
                            ]),
                          ]),
                        ),
                      ),
                  ]),
          );
          },
        ),
      );
}

class PackForm extends StatefulWidget {
  final Map<String, dynamic>? pack;
  /// Demande d'un producteur : le formulaire est prérempli, l'enregistrement la marque comme traitée.
  final Map<String, dynamic>? demande;
  const PackForm({super.key, this.pack, this.demande});
  @override
  State<PackForm> createState() => _PackFormState();
}

class _PackFormState extends State<PackForm> {
  final nom = TextEditingController(), desc = TextEditingController(), prix = TextEditingController();
  final Map<int, int> sel = {};
  List<Map<String, dynamic>> prods = [];
  String? err;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final pk = widget.pack;
    if (pk != null) {
      nom.text = '${pk['nom']}';
      desc.text = '${pk['description'] ?? ''}';
      prix.text = numStr(pk['prix']);
      for (final pp in L(pk['produits'])) {
        sel[n(pp['id']).toInt()] = n(M(pp['pivot'])['quantite']).toInt();
      }
    }
    final dm = widget.demande;
    if (dm != null) {
      nom.text = '${dm['nom']}';
      desc.text = '${dm['message'] ?? ''}';
      if (dm['prix_propose'] != null) prix.text = numStr(dm['prix_propose']);
      for (final pp in L(dm['produits'])) {
        sel[n(pp['produit_id']).toInt()] = n(pp['quantite']).toInt();
      }
    }
    Api.i.get('/admin/produits-liste').then((r) {
      if (mounted) setState(() => prods = L(r['data']));
    }).catchError((e) {
      if (mounted) setState(() => err = '$e');
    });
  }

  num get normale => prods.where((p) => sel.containsKey(n(p['id']).toInt())).fold<num>(0, (a, p) => a + n(p['prix_unitaire']) * sel[n(p['id']).toInt()]!);

  Future<void> save() async {
    final pr = parseNum(prix.text);
    if (nom.text.trim().isEmpty || pr == null) return snack(context, 'Nom et prix valides requis', err: true);
    if (sel.isEmpty) return snack(context, 'Choisissez au moins un produit', err: true);
    final body = <String, dynamic>{
      'nom': nom.text.trim(),
      'description': desc.text.trim(),
      'prix': pr,
      'produits': [for (final e in sel.entries) {'produit_id': e.key, 'quantite': e.value}],
    };
    setState(() => busy = true);
    final ok = await run(
      context,
      () => widget.demande != null
          ? Api.i.post('/admin/demandes-pack/${widget.demande!['id_demande']}/creer', body)
          : widget.pack == null
              ? Api.i.post('/admin/packs', body)
              : Api.i.put('/admin/packs/${widget.pack!['id']}', body),
      ok: widget.demande != null ? 'Pack créé : le producteur est prévenu' : 'Pack enregistré',
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: Text(widget.demande != null ? 'Créer le pack demandé' : (widget.pack == null ? 'Nouveau pack' : 'Modifier le pack'))),
        body: err != null
            ? ErrV(err!, () {})
            : ListView(padding: const EdgeInsets.all(16), children: [
                tf(nom, 'Nom du pack (ex : Panier étudiant)'),
                tf(desc, 'Description', lines: 2),
                tf(prix, 'Prix fixe du pack (FCFA)', type: TextInputType.number),
                Text('Valeur normale des produits choisis : ${fcfa(normale)}'),
                const SizedBox(height: 8),
                const Text('Produits du pack', style: TextStyle(fontWeight: FontWeight.bold)),
                if (prods.isEmpty) const Empty('Aucun produit en ligne'),
                for (final p in prods)
                  Card(
                    child: ListTile(
                      leading: Checkbox(
                        value: sel.containsKey(n(p['id']).toInt()),
                        onChanged: (v) => setState(() {
                          final id = n(p['id']).toInt();
                          if (v == true) {
                            sel[id] = 1;
                          } else {
                            sel.remove(id);
                          }
                        }),
                      ),
                      title: Text('${p['nom']}'),
                      subtitle: Text('${fcfa(p['prix_unitaire'])} / ${p['unite']} • ${M(p['producteur'])['nom_exploitation'] ?? ''}'),
                      trailing: sel.containsKey(n(p['id']).toInt())
                          ? Row(mainAxisSize: MainAxisSize.min, children: [
                              IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => setState(() { final id = n(p['id']).toInt(); if (sel[id]! > 1) sel[id] = sel[id]! - 1; })),
                              Text('${sel[n(p['id']).toInt()]}'),
                              IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () => setState(() { final id = n(p['id']).toInt(); sel[id] = sel[id]! + 1; })),
                            ])
                          : null,
                    ),
                  ),
                const SizedBox(height: 12),
                SizedBox(width: double.infinity, height: 48, child: FilledButton(onPressed: busy ? null : save, child: const Text('Enregistrer le pack'))),
              ]),
      );
}

// ---------- Suivi financier : abonnements (recette de la plateforme) et portefeuilles ----------
class FinancesScreen extends StatefulWidget {
  const FinancesScreen({super.key});
  @override
  State<FinancesScreen> createState() => _FinState();
}

class _FinState extends State<FinancesScreen> {
  int r = 0;

  Future<void> modifier(BuildContext x, String cle, String titre, dynamic actuel) async {
    final s = await askText(x, titre, initial: numStr(actuel));
    final v = parseNum(s ?? '');
    if (v == null || !x.mounted) return;
    final ok = await run(x, () => Api.i.put('/admin/tarifs', {cle: v}), ok: 'Tarif mis à jour');
    if (ok && mounted) setState(() => r++);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Abonnements et finances')),
        body: AsyncV<Map<String, dynamic>>(
          key: ValueKey(r),
          loader: () async => M((await Api.i.get('/admin/finances'))['data']),
          builder: (x, d, re) {
            final t = M(d['totaux']);
            final tar = M(d['tarifs']);
            Widget tarif(String cle, String titre, String suffixe) => ListTile(
                  dense: true,
                  title: Text(titre),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('${numStr(tar[cle])} $suffixe', style: const TextStyle(fontWeight: FontWeight.w700)),
                    IconButton(icon: const Icon(Icons.edit, size: 18), onPressed: () => modifier(x, cle, titre, tar[cle])),
                  ]),
                );
            return RefreshIndicator(
              onRefresh: re,
              child: ListView(padding: const EdgeInsets.all(12), children: [
                const Text('La plateforme ne prend plus de commission : elle vit des abonnements. L’argent des ventes va dans le portefeuille du producteur et du livreur.', style: TextStyle(color: kGris, height: 1.4)),
                const SizedBox(height: 8),
                GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 2, childAspectRatio: 1.5, children: [
                  Kpi('Abonnements ce mois-ci', fcfa(t['abonnements_mois']), Icons.workspace_premium),
                  Kpi('Abonnements (total)', fcfa(t['abonnements_total']), Icons.savings),
                  Kpi('Comptes à jour', '${t['abonnes_a_jour']}', Icons.verified),
                  Kpi('Comptes en retard (bloqués)', '${t['en_retard']}', Icons.block),
                  Kpi('Ventes livrées', fcfa(t['ventes_livrees']), Icons.check_circle),
                  Kpi('Soldes des producteurs', fcfa(t['soldes_producteurs']), Icons.agriculture),
                  Kpi('Soldes des livreurs', fcfa(t['soldes_livreurs']), Icons.two_wheeler),
                  Kpi('Argent déjà retiré', fcfa(t['retraits']), Icons.call_made),
                  Kpi('Remboursé aux clients', fcfa(t['rembourse']), Icons.currency_exchange),
                ]),
                const SizedBox(height: 8),
                Card(
                  child: Column(children: [
                    tarif('abonnement_producteur', 'Abonnement producteur (par mois)', 'FCFA'),
                    tarif('abonnement_livreur', 'Abonnement livreur (par mois)', 'FCFA'),
                    tarif('sacs_par_tour', 'Unités en gros par tour de véhicule', ''),
                    tarif('quantite_vehicule', 'Au détail : véhicule à partir de', 'unités'),
                  ]),
                ),
                const SizedBox(height: 8),
                const Text('Producteurs et livreurs', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                if (L(d['comptes']).isEmpty) const Empty('Aucun compte validé'),
                for (final p in L(d['comptes']))
                  Card(
                    child: ListTile(
                      leading: Icon(p['role'] == 'producteur' ? Icons.agriculture : Icons.two_wheeler, color: p['a_jour'] == true ? kVert : kRouge),
                      title: Text('${nm(p)} · ${p['nom_exploitation'] ?? ''}'),
                      subtitle: Text('${p['role']} · ${p['province'] ?? ''}\n${p['a_jour'] == true ? 'Abonné jusqu’au ${jour(p['date_fin'])}' : 'Abonnement en retard : compte bloqué'}'),
                      isThreeLine: true,
                      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Text('Solde', style: TextStyle(fontSize: 11)), Text(fcfa(p['solde']), style: const TextStyle(fontWeight: FontWeight.bold))]),
                    ),
                  ),
              ]),
            );
          },
        ),
      );
}
