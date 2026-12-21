import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'core.dart';
import 'detourage.dart';
import 'echanges.dart';

class ProducteurHome extends StatelessWidget {
  const ProducteurHome({super.key});
  @override
  Widget build(BuildContext c) => const Shell([
        ('Produits', Icons.inventory_2, ProduitsTab()),
        ('Commandes', Icons.receipt_long, ProdCommandes()),
        ('Ventes', Icons.bar_chart, VentesTab()),
        ('Profil', Icons.person, ProfilTab()),
      ]);
}

class ProduitsTab extends StatefulWidget {
  const ProduitsTab({super.key});
  @override
  State<ProduitsTab> createState() => _PTState();
}

class _PTState extends State<ProduitsTab> {
  int r = 0;
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Mes produits')),
        floatingActionButton: FloatingActionButton.extended(
          icon: const Icon(Icons.add),
          label: const Text('Nouveau'),
          onPressed: () async {
            if (await Navigator.push<bool>(c, MaterialPageRoute(builder: (_) => const ProduitForm())) == true) setState(() => r++);
          },
        ),
        body: Column(children: [
          const StatutBanner(),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: BandeauAbonnement()),
          Expanded(
            child: AsyncV<List<Map<String, dynamic>>>(
              key: ValueKey(r),
              loader: () async => L((await Api.i.get('/producteur/produits'))['data']),
              builder: (x, l, re) => RefreshIndicator(
                onRefresh: re,
                child: l.isEmpty
                    ? ListView(children: const [Empty('Aucun produit. Appuyez sur « Nouveau ».')])
                    : ListView(padding: const EdgeInsets.fromLTRB(8, 8, 8, 80), children: [
                        for (final p in l)
                          Card(
                            child: ListTile(
                              leading: ClipRRect(borderRadius: BorderRadius.circular(8), child: Img(p['photo_url'], h: 56, w: 56)),
                              title: Text('${p['nom']}'),
                              isThreeLine: true,
                              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${fcfa(p['prix_unitaire'])} / ${p['unite']}${p['mode_vente'] == 'LES_DEUX' ? ' • gros : ${fcfa(p['prix_gros'])} / ${p['unite_gros']}' : ''} • stock ${p['stock']}\n${M(p['categorie'])['libelle'] ?? ''} • ${modesVente[p['mode_vente']] ?? 'Au détail'}${L(p['options']).isNotEmpty ? ' • ${L(p['options']).length} option(s)' : ''}'),
                                const SizedBox(height: 4),
                                Wrap(spacing: 6, children: [
                                  SChip('${p['statut_validation']}', label: switch (p['statut_validation']) { 'VALIDE' => 'En ligne', 'REJETE' => 'Rejeté', _ => 'En contrôle' }),
                                  if (p['actif'] == false) const SChip('ANNULEE', label: 'Désactivé'),
                                ]),
                                if (p['statut_validation'] == 'REJETE' && p['motif_rejet'] != null) Text('Motif : ${p['motif_rejet']}', style: const TextStyle(fontSize: 12)),
                              ]),
                              trailing: PopupMenuButton<String>(
                                onSelected: (v) async {
                                  if (v == 'edit') {
                                    if (await Navigator.push<bool>(x, MaterialPageRoute(builder: (_) => ProduitForm(p: p))) == true) re();
                                  } else if (v == 'stock') {
                                    final s = await askText(x, 'Mettre à jour le stock', label: 'Nouveau stock', initial: '${p['stock']}');
                                    if (s != null && int.tryParse(s) != null && x.mounted) await call(x, () => Api.i.patch('/producteur/produits/${p['id']}/stock', {'stock': int.parse(s)}), re, 'Stock mis à jour');
                                  } else if (await confirm(x, 'Supprimer « ${p['nom']} » ?') && x.mounted) {
                                    await call(x, () => Api.i.delete('/producteur/produits/${p['id']}'), re, 'Produit supprimé');
                                  }
                                },
                                itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Modifier')), PopupMenuItem(value: 'stock', child: Text('Gérer le stock')), PopupMenuItem(value: 'del', child: Text('Supprimer'))],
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

class ProduitForm extends StatefulWidget {
  final Map<String, dynamic>? p;
  const ProduitForm({super.key, this.p});
  @override
  State<ProduitForm> createState() => _PFState();
}

class _PFState extends State<ProduitForm> {
  late final Map<String, TextEditingController> k;
  final files = <String, XFile>{};
  List<Map<String, dynamic>> cats = [];
  String? cat;
  bool busy = false;
  bool perissable = false;
  final duree = TextEditingController();
  String modeVente = 'DETAIL';
  final prixGros = TextEditingController(), uniteGros = TextEditingController(), contenance = TextEditingController();
  @override
  void initState() {
    super.initState();
    final p = M(widget.p);
    k = {
      for (final e in ['nom', 'description', 'prix_unitaire', 'unite', 'stock'])
        e: TextEditingController(text: p[e] == null ? '' : (e == 'prix_unitaire' ? '${n(p[e]).round()}' : '${p[e]}')),
      'options': TextEditingController(text: L(p['options']).map((o) => '${o['libelle']}=${n(o['prix_unitaire']).round()}').join('\n')),
    };
    cat = p['categorie_id']?.toString();
    perissable = p['perissable'] == true || p['perissable'] == 1;
    duree.text = '${p['duree_max_heures'] ?? ''}';
    modeVente = modesVente.containsKey(p['mode_vente']) ? '${p['mode_vente']}' : 'DETAIL';
    prixGros.text = p['prix_gros'] == null ? '' : '${n(p['prix_gros']).round()}';
    uniteGros.text = '${p['unite_gros'] ?? ''}';
    contenance.text = '${p['contenance_gros'] ?? ''}';
    Api.i.get('/categories').then((r) {
      if (mounted) setState(() => cats = L(r['data']));
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext c) {
    final edit = widget.p != null;
    return Scaffold(
      appBar: AppBar(title: Text(edit ? 'Modifier le produit' : 'Nouveau produit')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(children: [
              if (edit) Img(widget.p!['photo_url'], h: 140, w: double.infinity),
              PickBox('photo', 'Photo du produit', files),
              DropdownButtonFormField<String>(
                initialValue: cats.any((e) => '${e['id']}' == cat) ? cat : null,
                decoration: const InputDecoration(labelText: 'Catégorie', border: OutlineInputBorder()),
                items: [for (final e in cats) DropdownMenuItem(value: '${e['id']}', child: Text('${e['libelle']}'))],
                onChanged: (v) => setState(() => cat = v),
              ),
              const SizedBox(height: 12),
              tf(k['nom']!, 'Nom du produit'),
              tf(k['description']!, 'Description claire du produit', lines: 3),
              const Align(alignment: Alignment.centerLeft, child: Text('Comment vendez-vous ce produit ?', style: TextStyle(fontWeight: FontWeight.bold))),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in modesVente.entries) ChoiceChip(label: Text(e.value), selected: modeVente == e.key, onSelected: (_) => setState(() => modeVente = e.key)),
              ]),
              const Padding(
                padding: EdgeInsets.only(top: 6, bottom: 12),
                child: Text('En gros (sacs, grosses quantités) : la commande est livrée par un livreur qui a un véhicule, à un prix différent de la moto.', style: TextStyle(fontSize: 12, color: kGris)),
              ),
              tf(k['prix_unitaire']!, modeVente == 'GROS' ? 'Prix en gros (FCFA)' : 'Prix au détail (FCFA)', type: TextInputType.number),
              tf(k['unite']!, modeVente == 'GROS' ? 'Unité de vente en gros (sac de 50 kg, carton…)' : 'Unité (kg, régime, tas, litre...)'),
              if (modeVente == 'LES_DEUX') ...[
                tf(prixGros, 'Prix en gros (FCFA)', type: TextInputType.number),
                tf(uniteGros, 'Unité en gros (ex : sac de 50 kg)'),
                tf(contenance, 'Combien d’unités au détail dans 1 unité en gros ? (ex : 50)', type: TextInputType.number),
              ],
              tf(k['stock']!, 'Quantité disponible en stock', type: TextInputType.number),
              tf(k['options']!, 'Variations (facultatif) : une par ligne, format libellé=prix\nex :\n500g=1200\n1kg=2200', lines: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: perissable,
                onChanged: (v) => setState(() => perissable = v),
                title: const Text('Produit périssable'),
                subtitle: const Text('Poisson, viande, œufs, laitages, fruits fragiles… Il sera confié à un livreur équipé (glacière / frigo).'),
              ),
              if (perissable) tf(duree, 'À livrer en moins de … heures (ex : 6)', type: TextInputType.number),
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Le produit est contrôlé par l’administrateur (photo, prix, description) avant d’être visible. Modifier le nom, la description ou la photo relance ce contrôle.', style: TextStyle(fontSize: 12)),
              ),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          if (cat == null) return snack(c, 'Choisissez une catégorie', err: true);
                          if (modeVente == 'LES_DEUX' && (prixGros.text.trim().isEmpty || uniteGros.text.trim().isEmpty)) return snack(c, 'Indiquez le prix et l’unité de la vente en gros', err: true);
                          setState(() => busy = true);
                          // Nouvelle photo : le téléphone enlève le fond, comme pour les autres produits.
                          files.remove('photo_detouree');
                          final photo = files['photo'];
                          if (photo != null) {
                            snack(c, 'Préparation de la photo…');
                            final detouree = await detourerPhoto(photo);
                            if (detouree != null) files['photo_detouree'] = detouree;
                          }
                          if (!c.mounted) return;
                          final ok = await run(c, () => Api.i.multi(edit ? '/producteur/produits/${widget.p!['id']}' : '/producteur/produits', {'categorie_id': cat!, for (final e in k.entries) e.key: e.value.text.trim(), 'perissable': perissable ? '1' : '0', 'mode_vente': modeVente,
                            if (modeVente == 'LES_DEUX') ...{'prix_gros': prixGros.text.trim(), 'unite_gros': uniteGros.text.trim(), if (contenance.text.trim().isNotEmpty) 'contenance_gros': contenance.text.trim()}, if (perissable && duree.text.trim().isNotEmpty) 'duree_max_heures': duree.text.trim()}, files), ok: edit ? 'Produit modifié' : 'Produit envoyé pour contrôle');
                          if (!mounted) return;
                          setState(() => busy = false);
                          if (ok) Navigator.pop(context, true);
                        },
                  child: Text(edit ? 'Enregistrer' : 'Publier'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class ProdCommandes extends StatelessWidget {
  const ProdCommandes({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(leading: backBtn(c), title: const Text('Commandes reçues')),
        body: CmdList('/producteur/commandes', const {'': 'Toutes', 'PAYEE': 'À traiter', 'EN_PREPARATION': 'Préparation', 'PRETE_A_LIVRER': 'Prêtes', 'EN_LIVRAISON': 'En livraison', 'LIVREE': 'Livrées', 'ANNULEE': 'Annulées'}, (m) => ProdCmd(m['id']), (m) => 'Client : ${nm(M(M(m['client'])['user']))}'),
      );
}

class ProdCmd extends StatelessWidget {
  final dynamic id;
  const ProdCmd(this.id, {super.key});
  @override
  Widget build(BuildContext c) => CmdDetail('/producteur/commandes/$id', 'Détail de la commande', (x, d, re) {
        final s = d['statut'];
        final lv = M(d['livraison']), liv = M(lv['livreur']), lu = M(liv['user']);
        return [
          // Le producteur voit à quel livreur ses produits sont attribués
          if (lu.isNotEmpty)
            Card(
              color: kVertClair,
              child: ListTile(
                leading: const Icon(Icons.delivery_dining, color: kVert),
                title: Text('Livreur : ${nm(lu)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('Tél. ${lu['telephone'] ?? '-'} · ${liv['vehicule'] ?? ''}\nC’est lui qui vient récupérer vos produits.'),
                isThreeLine: true,
                trailing: estMonNumero(x, '${lu['telephone'] ?? ''}') ? null : IconButton(icon: const Icon(Icons.call), onPressed: () => appeler(x, '${lu['telephone'] ?? ''}')),
              ),
            ),
          if (s == 'PAYEE') ...[
            FilledButton.icon(icon: const Icon(Icons.check), label: const Text('Accepter la commande'), onPressed: () => call(x, () => Api.i.post('/producteur/commandes/$id/accepter', {}), re, 'Commande acceptée')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.close),
              label: const Text('Refuser (remboursement)'),
              onPressed: () async {
                final m = await askText(x, 'Motif du refus', label: 'Motif');
                if (m != null && m.isNotEmpty && x.mounted) await call(x, () => Api.i.post('/producteur/commandes/$id/refuser', {'motif': m}), re, 'Commande refusée');
              },
            ),
          ],
          if (s == 'EN_PREPARATION') FilledButton.icon(icon: const Icon(Icons.inventory), label: const Text('Produits préparés : prête à livrer'), onPressed: () => call(x, () => Api.i.post('/producteur/commandes/$id/preparer', {}), re, 'Commande prête, l’administrateur va assigner un livreur')),
          if (s == 'PRETE_A_LIVRER')
            FilledButton.icon(
              icon: const Icon(Icons.swap_horiz),
              label: Text(d['livraison'] == null ? 'Choisir un livreur' : 'Changer de livreur'),
              onPressed: () async {
                List<Map<String, dynamic>> l = [];
                if (!await run(x, () async => l = L((await Api.i.get('/producteur/livreurs-disponibles', {'commande': id}))['data']))) return;
                if (!x.mounted) return;
                if (l.isEmpty) return snack(x, d['type_livraison'] == 'VEHICULE' ? 'Aucun livreur avec véhicule disponible dans votre province' : 'Aucun livreur disponible dans votre province', err: true);
                final ch = await showDialog<Map<String, dynamic>>(
                  context: x,
                  builder: (y) => SimpleDialog(title: const Text('Choisir un livreur'), children: [for (final v in l) SimpleDialogOption(onPressed: () => Navigator.pop(y, v), child: Text('${nm(M(v['user']))} • ${v['vehicule'] ?? ''}${v['refrigere'] == true ? ' • ❄ équipé froid' : ''}'))]),
                );
                if (ch != null && x.mounted) await call(x, () => Api.i.post('/producteur/commandes/$id/livreur', {'livreur_id': ch['id']}), re, 'Livreur assigné : il reçoit toutes les informations de la course');
              },
            ),
          if (s != 'EN_ATTENTE_PAIEMENT' && s != 'ANNULEE') boutonDiscussion(x, id),
        ];
      });
}

class VentesTab extends StatelessWidget {
  const VentesTab({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(leading: backBtn(c), title: const Text('Mes ventes')),
        body: AsyncV<Map<String, dynamic>>(
          loader: () async => M((await Api.i.get('/producteur/ventes'))['data']),
          builder: (x, d, re) => RefreshIndicator(
            onRefresh: re,
            child: ListView(padding: const EdgeInsets.all(12), children: [
              GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 2, childAspectRatio: 1.6, children: [
                Kpi('Ventes', fcfa(d['chiffre_affaires']), Icons.payments),
                Kpi('Commandes', '${d['nombre_commandes']}', Icons.receipt_long),
                Kpi('À traiter', '${d['a_traiter']}', Icons.pending_actions),
              ]),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.account_balance_wallet, color: kVert),
                  title: const Text('Mon portefeuille'),
                  subtitle: const Text('Mon argent (sans commission), retirer quand je veux, avis des clients'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(x, MaterialPageRoute(builder: (_) => const PortefeuilleScreen())),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.card_giftcard, color: kVert),
                  title: const Text('Demander un pack thématique'),
                  subtitle: const Text('Proposez un pack avec vos produits : l’administrateur le crée'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(x, MaterialPageRoute(builder: (_) => const DemandesPack())),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.workspace_premium, color: kVert),
                  title: const Text('Mon abonnement'),
                  subtitle: Text('${fcfa(M(M(x.read<Auth>().user)['abonnement'])['tarif_mensuel'])} par mois pour vendre sur VivriersGo'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(x, MaterialPageRoute(builder: (_) => const AbonnementScreen())),
                ),
              ),
              const Text('Meilleurs produits', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              if (L(d['top_produits']).isEmpty) const Empty('Aucune vente pour le moment'),
              for (final t in L(d['top_produits'])) ListTile(title: Text('${t['nom_produit']}'), subtitle: Text('${t['quantite']} ${t['unite']} vendus'), trailing: Text(fcfa(t['ca']))),
            ]),
          ),
        ),
      );
}

// ---------- Demandes de pack thématique (le producteur propose, l'administrateur crée) ----------
class DemandesPack extends StatefulWidget {
  const DemandesPack({super.key});
  @override
  State<DemandesPack> createState() => _DemandesPackState();
}

class _DemandesPackState extends State<DemandesPack> {
  int r = 0;
  static const statuts = {'EN_ATTENTE': 'En attente', 'CREE': 'Pack créé', 'REFUSE': 'Refusée'};

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Mes demandes de pack')),
        floatingActionButton: FloatingActionButton.extended(
          icon: const Icon(Icons.add),
          label: const Text('Nouvelle demande'),
          onPressed: () async {
            if (await Navigator.push<bool>(c, MaterialPageRoute(builder: (_) => const DemandePackForm())) == true) setState(() => r++);
          },
        ),
        body: AsyncV<List<Map<String, dynamic>>>(
          key: ValueKey(r),
          loader: () async => L((await Api.i.get('/producteur/demandes-pack'))['data']),
          builder: (x, l, re) => RefreshIndicator(
            onRefresh: re,
            child: l.isEmpty
                ? ListView(children: const [Empty('Aucune demande.\nProposez un pack (ex : panier sauce graine) avec vos produits : l’administrateur le crée et le met en ligne.')])
                : ListView(padding: const EdgeInsets.fromLTRB(8, 8, 8, 80), children: [
                    for (final d in l)
                      Card(
                        child: ListTile(
                          title: Text('${d['nom']}'),
                          subtitle: Text('${L(d['produits']).length} produit(s) · ${dt(d['created_at'])}${'${d['reponse'] ?? ''}'.isNotEmpty ? '\nRéponse : ${d['reponse']}' : ''}'),
                          trailing: SChip(d['statut'] == 'CREE' ? 'VALIDE' : (d['statut'] == 'REFUSE' ? 'REJETE' : 'EN_ATTENTE'), label: statuts[d['statut']] ?? '${d['statut']}'),
                        ),
                      ),
                  ]),
          ),
        ),
      );
}

class DemandePackForm extends StatefulWidget {
  const DemandePackForm({super.key});
  @override
  State<DemandePackForm> createState() => _DemandePackFormState();
}

class _DemandePackFormState extends State<DemandePackForm> {
  final nom = TextEditingController(), prix = TextEditingController(), message = TextEditingController();
  final Map<int, int> sel = {};
  List<Map<String, dynamic>> prods = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    Api.i.get('/producteur/produits').then((r) {
      if (mounted) setState(() => prods = L(r['data']).where((p) => p['statut_validation'] == 'VALIDE' && p['actif'] != false).toList());
    }).catchError((_) {});
  }

  num get valeur => prods.where((p) => sel.containsKey(n(p['id']).toInt())).fold<num>(0, (a, p) => a + n(p['prix_unitaire']) * sel[n(p['id']).toInt()]!);

  Future<void> envoyer() async {
    if (nom.text.trim().isEmpty) return snack(context, 'Donnez un nom au pack', err: true);
    if (sel.isEmpty) return snack(context, 'Choisissez au moins un produit', err: true);
    setState(() => busy = true);
    final ok = await run(
      context,
      () => Api.i.post('/producteur/demandes-pack', {
        'nom': nom.text.trim(),
        if (prix.text.trim().isNotEmpty) 'prix_propose': num.tryParse(prix.text.trim()),
        'message': message.text.trim(),
        'produits': [for (final e in sel.entries) {'produit_id': e.key, 'quantite': e.value}],
      }),
      ok: 'Demande envoyée à l’administrateur',
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Demander un pack')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          tf(nom, 'Nom du pack (ex : Panier sauce graine)'),
          tf(prix, 'Prix proposé pour le pack (FCFA, facultatif)', type: TextInputType.number),
          tf(message, 'Message pour l’administrateur (facultatif)', lines: 2),
          Text('Valeur normale des produits choisis : ${fcfa(valeur)}', style: const TextStyle(color: kGris)),
          const SizedBox(height: 8),
          const Text('Mes produits à mettre dans le pack', style: TextStyle(fontWeight: FontWeight.bold)),
          if (prods.isEmpty) const Empty('Aucun produit en ligne pour le moment'),
          for (final p in prods)
            Card(
              child: ListTile(
                leading: Checkbox(
                  value: sel.containsKey(n(p['id']).toInt()),
                  onChanged: (v) => setState(() {
                    final id = n(p['id']).toInt();
                    v == true ? sel[id] = 1 : sel.remove(id);
                  }),
                ),
                title: Text('${p['nom']}'),
                subtitle: Text('${fcfa(p['prix_unitaire'])} / ${p['unite']}'),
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
          SizedBox(height: 48, child: FilledButton(onPressed: busy ? null : envoyer, child: const Text('Envoyer la demande'))),
        ]),
      );
}
