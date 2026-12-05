import 'admin_extra.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'core.dart';

class AdminHome extends StatelessWidget {
  const AdminHome({super.key});
  @override
  Widget build(BuildContext c) => const Shell([
        ('Accueil', Icons.dashboard, DashboardPro()),
        ('Commandes', Icons.receipt_long, AdminCommandes()),
        ('Validation', Icons.verified, Validation()),
        ('Plus', Icons.more_horiz, PlusPro()),
      ]);
}

class DashboardPro extends StatefulWidget {
  const DashboardPro({super.key});
  @override
  State<DashboardPro> createState() => _DashState();
}

class _DashState extends State<DashboardPro> {
  Map<String, dynamic>? d;
  String? err;
  Timer? t;
  DateTime? maj;
  @override
  void initState() {
    super.initState();
    load();
    t = Timer.periodic(const Duration(seconds: 10), (_) => load(true)); // temps réel
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> load([bool silent = false]) async {
    try {
      final r = await Api.i.get('/admin/dashboard');
      if (mounted) setState(() { d = M(r['data']); maj = DateTime.now(); err = null; });
    } on ApiError catch (e) {
      if (mounted && !silent) setState(() => err = e.message);
    }
  }

  @override
  Widget build(BuildContext c) {
    final x = d;
    String two(int v) => v.toString().padLeft(2, '0');
    return Scaffold(
      appBar: AppBar(title: const Text('Tableau de bord'), actions: [
        if (maj != null) Padding(padding: const EdgeInsets.only(right: 12), child: Center(child: Text('● Live ${two(maj!.hour)}:${two(maj!.minute)}:${two(maj!.second)}', style: const TextStyle(fontSize: 12, color: Colors.green)))),
      ]),
      body: x == null
          ? (err != null ? ErrV(err!, () => load()) : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: load,
              child: GridView.count(
                padding: const EdgeInsets.all(12),
                crossAxisCount: MediaQuery.of(c).size.width > 700 ? 4 : 2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1.4,
                children: [
                  Kpi('Chiffre d’affaires', fcfa(x['chiffre_affaires']), Icons.payments),
                  Kpi('Commandes (total)', '${M(x['commandes'])['total']}', Icons.receipt_long),
                  Kpi('Commandes en cours', '${M(x['commandes'])['en_cours']}', Icons.pending_actions),
                  Kpi('Livrées', '${M(x['commandes'])['livrees']}', Icons.check_circle),
                  Kpi('Échouées', '${M(x['commandes'])['echouees']}', Icons.warning),
                  Kpi('Livraisons à attribuer', '${x['a_attribuer']}', Icons.assignment_late),
                  Kpi('Livreurs disponibles', '${x['livreurs_disponibles']}', Icons.two_wheeler),
                  Kpi('Producteurs à valider', '${x['producteurs_a_valider']}', Icons.hourglass_top),
                  Kpi('Livreurs à valider', '${x['livreurs_a_valider']}', Icons.hourglass_bottom),
                  Kpi('Clients', '${M(x['utilisateurs'])['clients']}', Icons.person),
                  Kpi('Producteurs', '${M(x['utilisateurs'])['producteurs']}', Icons.agriculture),
                  Kpi('Livreurs', '${M(x['utilisateurs'])['livreurs']}', Icons.badge),
                  Kpi('Produits', '${x['produits']}', Icons.eco),
                ],
              ),
            ),
    );
  }
}

class AdminCommandes extends StatelessWidget {
  const AdminCommandes({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Toutes les commandes')),
        body: CmdList('/admin/commandes', const {'': 'Toutes', 'PRETE_A_LIVRER': 'À livrer', 'PAYEE': 'Payées', 'EN_PREPARATION': 'Préparation', 'EN_LIVRAISON': 'En livraison', 'LIVREE': 'Livrées', 'ECHOUEE': 'Échouées', 'ANNULEE': 'Annulées'}, (m) => AdminCmd(m['id']), (m) => '${nm(M(M(m['client'])['user']))} → ${M(m['producteur'])['nom_exploitation'] ?? ''}'),
      );
}

class AdminCmd extends StatelessWidget {
  final dynamic id;
  const AdminCmd(this.id, {super.key});
  @override
  Widget build(BuildContext c) => CmdDetail('/admin/commandes/$id', 'Commande #$id', (x, d, re) => [
        if (d['statut'] == 'PRETE_A_LIVRER' || d['statut'] == 'ECHOUEE')
          FilledButton.icon(icon: const Icon(Icons.assignment_ind), label: Text(d['statut'] == 'ECHOUEE' ? 'Livraison échouée (le livreur peut relancer)' : 'Assigner un livreur'), onPressed: d['statut'] == 'ECHOUEE' ? null : () async {
            List<Map<String, dynamic>> l = [];
            if (!await run(x, () async => l = L((await Api.i.get('/admin/livreurs', {'disponibles': 1}))['data']))) return;
            if (!x.mounted) return;
            if (l.isEmpty) return snack(x, 'Aucun livreur disponible', err: true);
            final ch = await showDialog<Map<String, dynamic>>(
              context: x,
              builder: (y) => SimpleDialog(title: const Text('Choisir un livreur disponible'), children: [for (final v in l) SimpleDialogOption(onPressed: () => Navigator.pop(y, v), child: Text('${nm(M(v['user']))} • ${v['vehicule'] ?? ''}'))]),
            );
            if (ch != null && x.mounted) await call(x, () => Api.i.post('/admin/commandes/$id/assigner', {'livreur_id': ch['id']}), re, 'Livreur assigné');
          }),
      ]);
}

// ---------- Validation producteurs / livreurs ----------
class Validation extends StatefulWidget {
  const Validation({super.key});
  @override
  State<Validation> createState() => _ValState();
}

class _ValState extends State<Validation> {
  int r = 0;
  @override
  Widget build(BuildContext c) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(title: const Text('Validation des comptes'), bottom: const TabBar(tabs: [Tab(text: 'Producteurs'), Tab(text: 'Livreurs')])),
          floatingActionButton: FloatingActionButton.extended(icon: const Icon(Icons.person_add), label: const Text('Créer un livreur'), onPressed: () async {
            if (await Navigator.push<bool>(c, MaterialPageRoute(builder: (_) => const LivreurForm())) == true) setState(() => r++);
          }),
          body: TabBarView(children: [Gest('producteurs', key: ValueKey('p$r')), Gest('livreurs', key: ValueKey('l$r'))]),
        ),
      );
}

class Gest extends StatefulWidget {
  final String type;
  const Gest(this.type, {super.key});
  @override
  State<Gest> createState() => _GestState();
}

class _GestState extends State<Gest> {
  String s = 'EN_ATTENTE';
  static const dl = {'carte_identite': 'Carte d’identité', 'photo_identite': 'Photo d’identité', 'photo_exploitation': 'Photo exploitation', 'carte_producteur': 'Carte producteur', 'papiers_vehicule': 'Papiers véhicule', 'carte_livreur': 'Carte livreur'};
  @override
  Widget build(BuildContext c) => Column(children: [
        Padding(padding: const EdgeInsets.all(8), child: SegmentedButton<String>(segments: const [ButtonSegment(value: 'EN_ATTENTE', label: Text('À valider')), ButtonSegment(value: 'VALIDE', label: Text('Validés')), ButtonSegment(value: 'REJETE', label: Text('Rejetés'))], selected: {s}, onSelectionChanged: (v) => setState(() => s = v.first))),
        Expanded(
          child: AsyncV<List<Map<String, dynamic>>>(
            key: ValueKey(s),
            loader: () async => L((await Api.i.get('/admin/${widget.type}', {'statut': s}))['data']),
            builder: (x, l, re) => RefreshIndicator(
              onRefresh: re,
              child: l.isEmpty
                  ? ListView(children: const [Empty('Aucun compte')])
                  : ListView(padding: const EdgeInsets.fromLTRB(8, 0, 8, 80), children: [
                      for (final m in l)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(widget.type == 'producteurs' ? '${m['nom_exploitation']}' : nm(M(m['user'])), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                              Text('${nm(M(m['user']))} • ${M(m['user'])['telephone'] ?? ''}\n${M(m['user'])['email'] ?? ''}'),
                              if (widget.type == 'producteurs') Text('Localisation : ${m['localisation']}\n${m['description'] ?? ''}') else Text('Véhicule : ${m['vehicule'] ?? ''}  •  ${m['disponible'] == true ? 'Disponible' : 'Indisponible'}'),
                              if (m['motif_rejet'] != null) Text('Motif : ${m['motif_rejet']}', style: const TextStyle(color: Colors.red)),
                              const SizedBox(height: 6),
                              Wrap(spacing: 6, children: [
                                for (final e in M(m['documents']).entries.where((e) => e.value == true))
                                  ActionChip(avatar: const Icon(Icons.image, size: 16), label: Text(dl[e.key] ?? e.key), onPressed: () => showDialog(context: x, builder: (y) => AlertDialog(title: Text(dl[e.key] ?? e.key), content: SingleChildScrollView(child: DocImg('/admin/documents/${widget.type}/${m['id']}/${e.key}')), actions: [TextButton(onPressed: () => Navigator.pop(y), child: const Text('Fermer'))]))),
                              ]),
                              const SizedBox(height: 6),
                              Row(children: [
                                if (s != 'VALIDE') FilledButton(onPressed: () => call(x, () => Api.i.post('/admin/${widget.type}/${m['id']}/valider', {}), re, 'Compte validé'), child: const Text('Valider')),
                                const SizedBox(width: 8),
                                if (s != 'REJETE') OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: Colors.red), onPressed: () async {
                                  final t = await askText(x, 'Motif du rejet', label: 'Motif');
                                  if (t != null && t.isNotEmpty && x.mounted) await call(x, () => Api.i.post('/admin/${widget.type}/${m['id']}/rejeter', {'motif': t}), re, 'Compte rejeté');
                                }, child: Text(s == 'VALIDE' ? 'Suspendre' : 'Rejeter')),
                              ]),
                            ]),
                          ),
                        ),
                    ]),
            ),
          ),
        ),
      ]);
}

class LivreurForm extends StatefulWidget {
  const LivreurForm({super.key});
  @override
  State<LivreurForm> createState() => _LFState();
}

class _LFState extends State<LivreurForm> {
  final k = ctl(['prenom', 'nom', 'email', 'telephone', 'vehicule', 'password']);
  final files = <String, XFile>{};
  bool busy = false;
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Créer un compte livreur')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(children: [
                tf(k['prenom']!, 'Prénom'), tf(k['nom']!, 'Nom'), tf(k['email']!, 'Email'), tf(k['telephone']!, 'Téléphone'), tf(k['vehicule']!, 'Type de véhicule'), tf(k['password']!, 'Mot de passe initial (8 car. min)', obscure: true),
                PickBox('carte_identite', 'Carte d’identité', files), PickBox('photo_identite', 'Photo d’identité', files), PickBox('papiers_vehicule', 'Papiers du véhicule', files), PickBox('carte_livreur', 'Carte de livreur (si possible)', files),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: busy ? null : () async {
                      setState(() => busy = true);
                      final ok = await run(c, () => Api.i.multi('/admin/livreurs', {for (final e in k.entries) e.key: e.value.text.trim()}, files), ok: 'Livreur créé');
                      if (!mounted) return;
                      setState(() => busy = false);
                      if (ok) Navigator.pop(context, true);
                    },
                    child: const Text('Créer le livreur'),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}

// ---------- Plus : catégories, utilisateurs, profil ----------
class Plus extends StatelessWidget {
  const Plus({super.key});
  @override
  Widget build(BuildContext c) {
    Widget t(IconData i, String s, Widget p) => ListTile(leading: Icon(i), title: Text(s), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => p)));
    return Scaffold(appBar: AppBar(title: const Text('Gestion')), body: ListView(children: [t(Icons.category, 'Catégories de produits', const Categories()), t(Icons.people, 'Tous les utilisateurs', const Users()), t(Icons.person, 'Mon compte / Déconnexion', const ProfilTab())]));
  }
}

class Categories extends StatefulWidget {
  const Categories({super.key});
  @override
  State<Categories> createState() => _CatsState();
}

class _CatsState extends State<Categories> {
  int r = 0;
  Future<void> save(Map<String, dynamic>? k) async {
    final l = await askText(context, k == null ? 'Nouvelle catégorie' : 'Modifier', label: 'Libellé', initial: '${k?['libelle'] ?? ''}');
    if (l == null || l.isEmpty || !mounted) return;
    final ok = await run(context, () => k == null ? Api.i.post('/admin/categories', {'libelle': l}) : Api.i.put('/admin/categories/${k['id']}', {'libelle': l}), ok: 'Catégorie enregistrée');
    if (ok) setState(() => r++);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Catégories')),
        floatingActionButton: FloatingActionButton(onPressed: () => save(null), child: const Icon(Icons.add)),
        body: AsyncV<List<Map<String, dynamic>>>(
          key: ValueKey(r),
          loader: () async => L((await Api.i.get('/categories'))['data']),
          builder: (x, l, re) => ListView(children: [
            for (final k in l)
              ListTile(
                leading: const Icon(Icons.category),
                title: Text('${k['libelle']}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(icon: const Icon(Icons.edit), onPressed: () => save(k)),
                  IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () async {
                    if (await confirm(x, 'Supprimer « ${k['libelle']} » ?') && x.mounted) await call(x, () => Api.i.delete('/admin/categories/${k['id']}'), re, 'Catégorie supprimée');
                  }),
                ]),
              ),
          ]),
        ),
      );
}

class Users extends StatefulWidget {
  const Users({super.key});
  @override
  State<Users> createState() => _UsersState();
}

class _UsersState extends State<Users> {
  final q = TextEditingController();
  String role = '', term = '';
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Utilisateurs')),
        body: Column(children: [
          Padding(padding: const EdgeInsets.all(8), child: TextField(controller: q, onSubmitted: (v) => setState(() => term = v.trim()), decoration: const InputDecoration(hintText: 'Rechercher (nom, email)...', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()))),
          SizedBox(height: 48, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [for (final e in const {'': 'Tous', 'client': 'Clients', 'producteur': 'Producteurs', 'livreur': 'Livreurs', 'admin': 'Admins'}.entries) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(e.value), selected: role == e.key, onSelected: (_) => setState(() => role = e.key)))])),
          Expanded(
            child: AsyncV<List<Map<String, dynamic>>>(
              key: ValueKey('$role|$term'),
              loader: () async => L((await Api.i.get('/admin/utilisateurs', {'role': role, 'q': term}))['data']),
              builder: (x, l, re) => RefreshIndicator(
                onRefresh: re,
                child: ListView(children: [
                  for (final u in l)
                    ListTile(
                      leading: CircleAvatar(child: Text('${u['prenom'] ?? ''}${u['nom']}'.substring(0, 1).toUpperCase())),
                      title: Text(nm(u)),
                      subtitle: Text('${u['email'] ?? ''}\n${u['role']}'),
                      isThreeLine: true,
                      trailing: Switch(value: u['actif'] == true, onChanged: u['role'] == 'admin' ? null : (v) => call(x, () => Api.i.patch('/admin/utilisateurs/${u['id']}/etat', {'actif': v}), re, v ? 'Compte activé' : 'Compte désactivé')),
                      onTap: () async {
                        Map<String, dynamic> r = {};
                        if (!await run(x, () async => r = M(await Api.i.get('/admin/utilisateurs/${u['id']}'))) || !x.mounted) return;
                        final st = M(r['stats']);
                        showDialog(context: x, builder: (y) => AlertDialog(title: Text(nm(u)), content: Text('Rôle : ${u['role']}\nEmail : ${u['email'] ?? '-'}\nTéléphone : ${u['telephone'] ?? '-'}\nActif : ${u['actif'] == true ? 'oui' : 'non'}\n${st.entries.map((e) => '${e.key} : ${e.value}').join('\n')}'), actions: [TextButton(onPressed: () => Navigator.pop(y), child: const Text('Fermer'))]));
                      },
                    ),
                ]),
              ),
            ),
          ),
        ]),
      );
}