import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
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
                                Text('${fcfa(p['prix_unitaire'])} / ${p['unite']} • stock ${p['stock']}\n${M(p['categorie'])['libelle'] ?? ''}${L(p['options']).isNotEmpty ? ' • ${L(p['options']).length} option(s)' : ''}'),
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
              tf(k['prix_unitaire']!, 'Prix unitaire (FCFA)', type: TextInputType.number),
              tf(k['unite']!, 'Unité (kg, sac, régime, tas, litre...)'),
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
                          final ok = await run(c, () => Api.i.multi(edit ? '/producteur/produits/${widget.p!['id']}' : '/producteur/produits', {'categorie_id': cat!, for (final e in k.entries) e.key: e.value.text.trim(), 'perissable': perissable ? '1' : '0', if (perissable && duree.text.trim().isNotEmpty) 'duree_max_heures': duree.text.trim()}, files), ok: edit ? 'Produit modifié' : 'Produit envoyé pour contrôle');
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
        return [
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
                if (!await run(x, () async => l = L((await Api.i.get('/producteur/livreurs-disponibles'))['data']))) return;
                if (!x.mounted) return;
                if (l.isEmpty) return snack(x, 'Aucun livreur disponible', err: true);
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
                Kpi('Chiffre d’affaires', fcfa(d['chiffre_affaires']), Icons.payments),
                Kpi('Commandes', '${d['nombre_commandes']}', Icons.receipt_long),
                Kpi('À traiter', '${d['a_traiter']}', Icons.pending_actions),
              ]),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.account_balance_wallet, color: kVert),
                  title: const Text('Mes versements et mon solde'),
                  subtitle: const Text('Argent reçu, reste à recevoir, avis des clients'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(x, MaterialPageRoute(builder: (_) => const VersementsProducteur())),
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