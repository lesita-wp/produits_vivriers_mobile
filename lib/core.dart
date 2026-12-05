import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart';

// Chrome / Windows : 127.0.0.1  |  Émulateur Android : http://10.0.2.2:8000/api/v1
// Chrome : 127.0.0.1  |  Émulateur Android : 10.0.2.2
// Vrai téléphone : mettre l'IP du PC (ipconfig), ex. 'http://192.168.1.20:8000/api/v1'
final String baseUrl = kIsWeb
    ? 'http://127.0.0.1:8000/api/v1'
    : defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:8000/api/v1'
        : 'http://127.0.0.1:8000/api/v1';
        final navKey = GlobalKey<NavigatorState>();
       final msgKey = GlobalKey<ScaffoldMessengerState>();

// ---------- Utilitaires ----------
num n(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;
Map<String, dynamic> M(dynamic x) => x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{};
List<Map<String, dynamic>> L(dynamic x) => (x is List ? x : []).map((e) => M(e)).toList();
String nm(dynamic u) => u == null ? '' : '${u['prenom'] ?? ''} ${u['nom'] ?? ''}'.trim();
String fcfa(dynamic v) {
  final s = n(v).round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '$b FCFA';
}

String dt(dynamic s) {
  final d = DateTime.tryParse('${s ?? ''}')?.toLocal();
  if (d == null) return '';
  String t(int x) => x.toString().padLeft(2, '0');
  return '${t(d.day)}/${t(d.month)}/${d.year} ${t(d.hour)}:${t(d.minute)}';
}

const modes = {
  'AIRTEL_MONEY': 'Airtel Money',
  'MOOV_MONEY': 'Moov Money',
  'CARTE_BANCAIRE': 'Carte bancaire',
  'ESPECES': 'Espèces à la livraison',
};
const lib = {
  'EN_ATTENTE_PAIEMENT': 'À payer', 'PAYEE': 'Payée', 'EN_PREPARATION': 'En préparation',
  'PRETE_A_LIVRER': 'Prête à livrer', 'EN_LIVRAISON': 'En livraison', 'LIVREE': 'Livrée',
  'ECHOUEE': 'Échouée', 'ANNULEE': 'Annulée', 'EN_ATTENTE': 'En attente', 'ASSIGNEE': 'Assignée',
  'ACCEPTEE': 'Acceptée', 'EN_COURS': 'En cours', 'VALIDE': 'Validé', 'REJETE': 'Rejeté',
  'ACCEPTE': 'Accepté', 'REFUSE': 'Refusé', 'REMBOURSE': 'Remboursé',
};
const creneaux = {'IMMEDIAT': 'Dès que possible', 'APRES_MIDI': 'Cet après-midi', 'LENDEMAIN_MATIN': 'Demain matin'};
Color sc(String s) => switch (s) {
      'LIVREE' || 'VALIDE' || 'ACCEPTE' => Colors.green,
      'ANNULEE' || 'REJETE' || 'REFUSE' => Colors.red,
      'ECHOUEE' => Colors.deepOrange,
      'EN_ATTENTE_PAIEMENT' || 'EN_ATTENTE' || 'ASSIGNEE' => Colors.orange,
      'EN_LIVRAISON' || 'EN_COURS' || 'ACCEPTEE' => Colors.blue,
      _ => Colors.teal,
    };
void snack(BuildContext c, String m, {bool err = false}) {
  ScaffoldMessenger.of(c).hideCurrentSnackBar();
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m), backgroundColor: err ? Colors.red.shade700 : Colors.green.shade700));
}

Future<bool> run(BuildContext c, Future<void> Function() f, {String? ok}) async {
  try {
    await f();
    if (c.mounted && ok != null) snack(c, ok);
    return true;
  } on ApiError catch (e) {
    if (c.mounted) snack(c, e.message, err: true);
  } catch (e) {
    if (c.mounted) snack(c, 'Erreur : $e', err: true);
  }
  return false;
}

Future<void> call(BuildContext c, Future<void> Function() f, Future<void> Function() reload, String ok) async {
  if (await run(c, f, ok: ok)) await reload();
}

Future<String?> askText(BuildContext c, String title, {String? label, String? initial}) {
  final t = TextEditingController(text: initial);
  return showDialog<String>(
    context: c,
    builder: (x) => AlertDialog(
      title: Text(title),
      content: TextField(controller: t, autofocus: true, decoration: InputDecoration(labelText: label)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(x), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(x, t.text.trim()), child: const Text('OK')),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext c, String m) async =>
    await showDialog<bool>(
      context: c,
      builder: (x) => AlertDialog(content: Text(m), actions: [
        TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Non')),
        FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Oui')),
      ]),
    ) ??
    false;

Widget tf(TextEditingController c, String l, {bool obscure = false, int lines = 1, TextInputType? type}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(controller: c, obscureText: obscure, maxLines: lines, keyboardType: type, decoration: InputDecoration(labelText: l, border: const OutlineInputBorder())),
    );
Map<String, TextEditingController> ctl(List<String> k) => {for (final e in k) e: TextEditingController()};

// ---------- API ----------
class ApiError implements Exception {
  final String message;
  final int? code;
  ApiError(this.message, [this.code]);
  @override
  String toString() => message;
}

class Api {
  static final Api i = Api._();
  Api._();
  String? token;
  Future<void> load() async => token = (await SharedPreferences.getInstance()).getString('token');
  Future<void> setToken(String? t) async {
    token = t;
    final p = await SharedPreferences.getInstance();
    t == null ? await p.remove('token') : await p.setString('token', t);
  }

  Map<String, String> get h => {'Accept': 'application/json', if (token != null) 'Authorization': 'Bearer $token'};
  Uri u(String p, [Map<String, dynamic>? q]) {
    final m = <String, String>{};
    q?.forEach((k, v) {
      if (v != null && '$v'.isNotEmpty) m[k] = '$v';
    });
    return Uri.parse('$baseUrl$p').replace(queryParameters: m.isEmpty ? null : m);
  }

  dynamic _r(http.Response r) {
    dynamic b;
    try {
      b = r.body.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {}
    if (r.statusCode >= 200 && r.statusCode < 300) return b;
    var m = 'Erreur ${r.statusCode}';
    if (b is Map) {
      if (b['errors'] is Map && (b['errors'] as Map).isNotEmpty) {
        final e = (b['errors'] as Map).values.first;
        m = e is List ? e.first.toString() : '$e';
      } else if (b['message'] != null) {
        m = '${b['message']}';
      }
    }
    throw ApiError(m, r.statusCode);
  }

  Future<dynamic> _s(Future<http.Response> Function() f) async {
    try {
      return _r(await f().timeout(const Duration(seconds: 30)));
    } on TimeoutException {
      throw ApiError('Le serveur ne répond pas.');
    } on http.ClientException catch (e) {
      throw ApiError('Serveur injoignable (${e.message}). Vérifiez que l’API tourne.');
    }
  }

  Map<String, String> get hj => {...h, 'Content-Type': 'application/json'};
  Future<dynamic> get(String p, [Map<String, dynamic>? q]) => _s(() => http.get(u(p, q), headers: h));
  Future<dynamic> post(String p, [Map<String, dynamic>? b]) => _s(() => http.post(u(p), headers: hj, body: jsonEncode(b ?? {})));
  Future<dynamic> put(String p, [Map<String, dynamic>? b]) => _s(() => http.put(u(p), headers: hj, body: jsonEncode(b ?? {})));
  Future<dynamic> patch(String p, [Map<String, dynamic>? b]) => _s(() => http.patch(u(p), headers: hj, body: jsonEncode(b ?? {})));
  Future<dynamic> delete(String p) => _s(() => http.delete(u(p), headers: h));
  Future<dynamic> multi(String p, Map<String, String> f, [Map<String, XFile> files = const {}]) => _s(() async {
        final rq = http.MultipartRequest('POST', u(p))..headers.addAll(h)..fields.addAll(f);
        for (final e in files.entries) {
          rq.files.add(http.MultipartFile.fromBytes(e.key, await e.value.readAsBytes(), filename: e.value.name));
        }
        return http.Response.fromStream(await rq.send());
      });
  Future<Uint8List> bytes(String p) async {
    try {
      final r = await http.get(u(p), headers: h);
      if (r.statusCode != 200) throw ApiError('Document introuvable', r.statusCode);
      return r.bodyBytes;
    } on http.ClientException {
      throw ApiError('Réseau indisponible');
    }
  }
}

// ---------- Providers ----------
class Auth extends ChangeNotifier {
  Map<String, dynamic>? user;
  bool ready = false;
  String get role => '${user?['role'] ?? 'visiteur'}';
  Future<void> init() async {
    await Api.i.load();
    if (Api.i.token != null) {
      try {
        user = M((await Api.i.get('/me'))['data']);
      } on ApiError catch (e) {
        if (e.code == 401 || e.code == 403) await Api.i.setToken(null);
      }
    }
    ready = true;
    notifyListeners();
  }

  Future<void> _ok(dynamic r) async {
    await Api.i.setToken(r['token']);
    user = M(r['user']);
    notifyListeners();
  }

  Future<void> login(String id, String pw) async => _ok(await Api.i.post('/login', {'identifiant': id, 'password': pw}));
  Future<String> register(Map<String, String> f, Map<String, XFile> files) async {
    final r = await Api.i.multi('/register', f, files);
    await _ok(r);
    return '${r['message']}';
  }

  Future<void> update(Map<String, dynamic> d) async {
    user = M((await Api.i.put('/me', d))['data']);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await Api.i.post('/logout');
    } catch (_) {}
    await Api.i.setToken(null);
    user = null;
    notifyListeners();
  }
}

class Cart extends ChangeNotifier {
  List<Map<String, dynamic>> items = [];
  List<Map<String, dynamic>> packs = [];

  Future<void> load() async {
    final s = (await SharedPreferences.getInstance()).getString('cart2');
    if (s != null) {
      final m = jsonDecode(s);
      items = L(m['items']);
      packs = L(m['packs']);
    }
    notifyListeners();
  }

  void _save() {
    SharedPreferences.getInstance().then((p) => p.setString('cart2', jsonEncode({'items': items, 'packs': packs})));
    notifyListeners();
  }

  String keyOf(Map i) => '${i['id']}-${i['option_id'] ?? 0}';

  void add(Map p, int q, {Map? option}) {
    final stock = n(p['stock']).toInt();
    final oid = option == null ? null : option['id'];
    final k = '${p['id']}-${oid ?? 0}';
    final i = items.indexWhere((e) => keyOf(e) == k);
    if (i >= 0) {
      items[i]['qty'] = (n(items[i]['qty']) + q).clamp(1, stock < 1 ? 1 : stock).toInt();
    } else {
      items.add({
        'id': p['id'], 'nom': p['nom'], 'unite': p['unite'], 'photo': p['photo_url'], 'stock': stock, 'qty': q,
        'prix': option == null ? n(p['prix_unitaire']) : n(option['prix_unitaire']),
        'option_id': oid, 'option_label': option?['libelle'],
      });
    }
    _save();
  }

  void setQty(String key, int q) {
    final i = items.indexWhere((e) => keyOf(e) == key);
    if (i < 0) return;
    if (q < 1) {
      items.removeAt(i);
    } else {
      final s = n(items[i]['stock']).toInt();
      items[i]['qty'] = q.clamp(1, s < 1 ? 1 : s).toInt();
    }
    _save();
  }

  void addPack(Map pk, int q) {
    final i = packs.indexWhere((e) => e['id'] == pk['id']);
    if (i >= 0) {
      packs[i]['qty'] = n(packs[i]['qty']).toInt() + q;
    } else {
      packs.add({'id': pk['id'], 'nom': pk['nom'], 'prix': n(pk['prix']), 'qty': q});
    }
    _save();
  }

  void setPackQty(dynamic id, int q) {
    final i = packs.indexWhere((e) => e['id'] == id);
    if (i < 0) return;
    if (q < 1) {
      packs.removeAt(i);
    } else {
      packs[i]['qty'] = q;
    }
    _save();
  }

  void clear() {
    items = [];
    packs = [];
    _save();
  }

  bool get isEmpty => items.isEmpty && packs.isEmpty;
  num get total =>
      items.fold<num>(0, (a, e) => a + n(e['prix']) * n(e['qty'])) + packs.fold<num>(0, (a, e) => a + n(e['prix']) * n(e['qty']));
  int get count => items.fold<int>(0, (a, e) => a + n(e['qty']).toInt()) + packs.fold<int>(0, (a, e) => a + n(e['qty']).toInt());

  Map<String, dynamic> payload() => {
        'items': [
          for (final i in items) {'produit_id': i['id'], 'quantite': i['qty'], if (i['option_id'] != null) 'option_id': i['option_id']}
        ],
        'packs': [
          for (final p in packs) {'pack_id': p['id'], 'quantite': p['qty']}
        ],
      };
}
// ---------- Widgets ----------
class SChip extends StatelessWidget {
  final String s;
  final String? label;
  const SChip(this.s, {super.key, this.label});
  @override
  Widget build(BuildContext c) {
    final k = sc(s);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: k.withAlpha(30), borderRadius: BorderRadius.circular(12), border: Border.all(color: k.withAlpha(120))),
      child: Text(label ?? lib[s] ?? s, style: TextStyle(color: k, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class Img extends StatelessWidget {
  final String? url;
  final double h, w;
  const Img(this.url, {super.key, this.h = 64, this.w = 64});
  @override
  Widget build(BuildContext c) {
    final ph = Container(height: h, width: w, color: Colors.green.shade50, child: const Icon(Icons.eco, color: Colors.green));
    return url == null ? ph : Image.network(url!, height: h, width: w, fit: BoxFit.cover, errorBuilder: (_, _, _) => ph);
  }
}

class Empty extends StatelessWidget {
  final String m;
  const Empty(this.m, {super.key});
  @override
  Widget build(BuildContext c) => Padding(padding: const EdgeInsets.all(48), child: Center(child: Text(m, style: const TextStyle(color: Colors.grey), textAlign: TextAlign.center)));
}

class ErrV extends StatelessWidget {
  final String m;
  final VoidCallback retry;
  const ErrV(this.m, this.retry, {super.key});
  @override
  Widget build(BuildContext c) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline, size: 44, color: Colors.red),
            const SizedBox(height: 8),
            Text(m, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: retry, child: const Text('Réessayer')),
          ]),
        ),
      );
}

class AsyncV<T> extends StatefulWidget {
  final Future<T> Function() loader;
  final Widget Function(BuildContext, T, Future<void> Function()) builder;
  const AsyncV({super.key, required this.loader, required this.builder});
  @override
  State<AsyncV<T>> createState() => _AsyncVState<T>();
}

class _AsyncVState<T> extends State<AsyncV<T>> {
  late Future<T> f = widget.loader();
  Future<void> reload() async {
    final n = widget.loader();
    setState(() => f = n);
    try {
      await n;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext c) => FutureBuilder<T>(
        future: f,
        builder: (x, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError) return ErrV('${s.error}', reload);
          return widget.builder(x, s.data as T, reload);
        },
      );
}

class PickBox extends StatefulWidget {
  final String k, label;
  final Map<String, XFile> files;
  const PickBox(this.k, this.label, this.files, {super.key});
  @override
  State<PickBox> createState() => _PickBoxState();
}

class _PickBoxState extends State<PickBox> {
  @override
  Widget build(BuildContext c) {
    final f = widget.files[widget.k];
    return Card(
      child: ListTile(
        leading: Icon(f == null ? Icons.upload_file : Icons.check_circle, color: f == null ? null : Colors.green),
        title: Text(widget.label),
        subtitle: Text(f?.name ?? 'Appuyer pour choisir une image'),
        onTap: () async {
          final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80, maxWidth: 1400);
          if (x != null) setState(() => widget.files[widget.k] = x);
        },
      ),
    );
  }
}

class DocImg extends StatelessWidget {
  final String path;
  const DocImg(this.path, {super.key});
  @override
  Widget build(BuildContext c) => FutureBuilder<Uint8List>(
        future: Api.i.bytes(path),
        builder: (x, s) => s.connectionState != ConnectionState.done
            ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            : s.hasError
                ? const Padding(padding: EdgeInsets.all(12), child: Text('Document indisponible'))
                : Image.memory(s.data!, height: 260, fit: BoxFit.contain),
      );
}

class Kpi extends StatelessWidget {
  final String l, v;
  final IconData i;
  const Kpi(this.l, this.v, this.i, {super.key});
  @override
  Widget build(BuildContext c) => Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(i, color: Colors.green),
            const SizedBox(height: 4),
            Text(v, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16), textAlign: TextAlign.center),
            Text(l, style: const TextStyle(fontSize: 12, color: Colors.grey), textAlign: TextAlign.center),
          ]),
        ),
      );
}

typedef Tab3 = (String, IconData, Widget);

class TabScope extends InheritedWidget {
  final int index;
  final void Function(int) go;
  const TabScope({super.key, required this.index, required this.go, required super.child});
  static TabScope? maybeOf(BuildContext c) => c.dependOnInheritedWidgetOfExactType<TabScope>();
  @override
  bool updateShouldNotify(TabScope o) => index != o.index;
}

/// Bouton retour pour les écrans des onglets (renvoie au 1er onglet).
Widget? backBtn(BuildContext c) {
  final t = TabScope.maybeOf(c);
  if (t != null && t.index != 0) {
    return IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'Retour', onPressed: () => t.go(0));
  }
  return null;
}

class Shell extends StatefulWidget {
  final List<Tab3> tabs;
  const Shell(this.tabs, {super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int i = 0;
  @override
  Widget build(BuildContext c) => TabScope(
        index: i,
        go: (v) => setState(() => i = v),
        child: PopScope(
          canPop: i == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) setState(() => i = 0);
          },
          child: Scaffold(
            body: widget.tabs[i].$3,
            bottomNavigationBar: NavigationBar(
              selectedIndex: i,
              onDestinationSelected: (v) => setState(() => i = v),
              destinations: [for (final t in widget.tabs) NavigationDestination(icon: Icon(t.$2), label: t.$1)],
            ),
          ),
        ),
      );
}

class StatutBanner extends StatelessWidget {
  const StatutBanner({super.key});
  @override
  Widget build(BuildContext c) {
    final u = M(c.watch<Auth>().user);
    final p = M(u['producteur'] ?? u['livreur']);
    if (p.isEmpty || p['statut'] == 'VALIDE') return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: Colors.orange.shade100,
      padding: const EdgeInsets.all(12),
      child: Text(p['statut'] == 'REJETE'
          ? 'Compte rejeté : ${p['motif_rejet'] ?? ''}'
          : 'Compte en attente de validation par l’administrateur. Toutes les fonctions seront disponibles après validation.'),
    );
  }
}

/// Détail d'une commande (réutilisé par client, producteur, livreur, admin)
Future<void> appeler(BuildContext c, String? tel) async {
  if (tel == null || tel.trim().isEmpty) {
    snack(c, 'Numéro indisponible', err: true);
    return;
  }
  final ok = await launchUrl(Uri(scheme: 'tel', path: tel.trim()));
  if (!ok && c.mounted) snack(c, 'Impossible de lancer l’appel', err: true);
}

class CommandeCard extends StatelessWidget {
  final Map<String, dynamic> c;
  const CommandeCard(this.c, {super.key});
  Widget row(IconData i, String t, [String? s, Widget? trailing]) =>
      ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(i, size: 20), title: Text(t), subtitle: s == null || s.isEmpty ? null : Text(s), trailing: trailing);
  Widget tel(BuildContext x, String? t) => (t == null || t.isEmpty)
      ? const SizedBox.shrink()
      : IconButton(icon: const Icon(Icons.call, color: Colors.green), tooltip: 'Appeler', onPressed: () => appeler(x, t));
  Widget ligne(String l, String v) => ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(l), trailing: Text(v));
  @override
  Widget build(BuildContext x) {
    final cl = M(c['client']), clu = M(cl['user']), pr = M(c['producteur']), pu = M(pr['user']);
    final pa = M(c['paiement']), lv = M(c['livraison']), lu = M(M(lv['livreur'])['user']);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [SChip('${c['statut']}', label: '${c['statut_libelle']}'), const Spacer(), Text(dt(c['created_at']), style: const TextStyle(color: Colors.grey, fontSize: 12))]),
      const SizedBox(height: 8),
      if (clu.isNotEmpty) row(Icons.person, 'Client : ${nm(clu)}', '${clu['telephone'] ?? ''}', tel(x, clu['telephone']?.toString())),
      if (pr.isNotEmpty) row(Icons.agriculture, '${pr['nom_exploitation']}', '${pr['localisation']}', tel(x, pu['telephone']?.toString())),
      row(Icons.location_on, 'Adresse de livraison', '${c['adresse_livraison']}'),
      row(Icons.schedule, 'Créneau : ${c['creneau_libelle'] ?? ''}'),
      const Divider(),
      for (final l in L(c['lignes']))
        ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('${l['quantite']} ${l['unite']} × ${l['nom_produit']}'), trailing: Text(fcfa(n(l['quantite']) * n(l['prix_unitaire'])))),
      const Divider(),
      if (n(c['remise']) > 0) ligne('Remise${c['code_promo'] != null ? ' (${c['code_promo']})' : ''}', '- ${fcfa(c['remise'])}'),
      if (n(c['frais_livraison']) > 0) ligne('Frais de livraison', fcfa(c['frais_livraison'])),
      ListTile(contentPadding: EdgeInsets.zero, title: const Text('Total', style: TextStyle(fontWeight: FontWeight.bold)), trailing: Text(fcfa(c['montant_total']), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18))),
      if (pa.isNotEmpty) ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.payments), title: Text('Paiement : ${modes[pa['mode']] ?? pa['mode']}'), trailing: SChip('${pa['statut']}')),
      if (lv.isNotEmpty)
        row(Icons.local_shipping, 'Livraison : ${lib[lv['statut']] ?? lv['statut']}', lu.isEmpty ? 'Aucun livreur assigné' : 'Livreur : ${nm(lu)} • ${lu['telephone'] ?? ''}', tel(x, lu['telephone']?.toString())),
      if (c['motif_annulation'] != null) Text('Motif : ${c['motif_annulation']}', style: const TextStyle(color: Colors.red)),
      if (L(c['historiques']).isNotEmpty) ...[
        const Divider(),
        const Text('Suivi', style: TextStyle(fontWeight: FontWeight.bold)),
        for (final h in L(c['historiques']))
          ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.history, size: 20), title: Text(lib['${h['statut']}'] ?? '${h['statut']}'), subtitle: Text('${dt(h['created_at'])}  ${h['commentaire'] ?? ''}')),
      ],
    ]);
  }
}

class CmdList extends StatefulWidget {
  final String path;
  final Map<String, String> filtres;
  final Widget Function(Map<String, dynamic>) detail;
  final String Function(Map<String, dynamic>) sub;
  const CmdList(this.path, this.filtres, this.detail, this.sub, {super.key});
  @override
  State<CmdList> createState() => _CmdListState();
}

class _CmdListState extends State<CmdList> {
  String s = '';
  @override
  Widget build(BuildContext c) => Column(children: [
        SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.all(8), children: [
            for (final e in widget.filtres.entries)
              Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(e.value), selected: s == e.key, onSelected: (_) => setState(() => s = e.key))),
          ]),
        ),
        Expanded(
          child: AsyncV<List<Map<String, dynamic>>>(
            key: ValueKey(s),
            loader: () async => L((await Api.i.get(widget.path, {'statut': s}))['data']),
            builder: (ctx, l, re) => RefreshIndicator(
              onRefresh: re,
              child: l.isEmpty
                  ? ListView(children: const [Empty('Aucune commande')])
                  : ListView(padding: const EdgeInsets.all(8), children: [
                      for (final m in l)
                        Card(
                          child: ListTile(
                            title: Text('Commande #${m['id']}'),
                            subtitle: Text('${dt(m['created_at'])}\n${widget.sub(m)}'),
                            isThreeLine: true,
                            trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [SChip('${m['statut']}'), Text(fcfa(m['montant_total']), style: const TextStyle(fontSize: 12))]),
                            onTap: () async {
                              await Navigator.push(ctx, MaterialPageRoute(builder: (_) => widget.detail(m)));
                              re();
                            },
                          ),
                        ),
                    ]),
            ),
          ),
        ),
      ]);
}

class CmdDetail extends StatefulWidget {
  final String path, title;
  final Map<String, dynamic> Function(Map<String, dynamic>)? pick;
  final List<Widget> Function(BuildContext, Map<String, dynamic>, Future<void> Function()) actions;
  const CmdDetail(this.path, this.title, this.actions, {super.key, this.pick});
  @override
  State<CmdDetail> createState() => _CmdDetailState();
}

class _CmdDetailState extends State<CmdDetail> {
  Map<String, dynamic>? d;
  String? err;
  Timer? t;
  @override
  void initState() {
    super.initState();
    load();
    t = Timer.periodic(const Duration(seconds: 15), (_) => load(true)); // suivi en temps réel
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> load([bool silent = false]) async {
    try {
      final r = await Api.i.get(widget.path);
      if (mounted) setState(() { d = M(r['data']); err = null; });
    } on ApiError catch (e) {
      if (mounted && !silent) setState(() => err = e.message);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: d == null
            ? (err != null ? ErrV(err!, () => load()) : const Center(child: CircularProgressIndicator()))
            : RefreshIndicator(
                onRefresh: load,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  CommandeCard(widget.pick?.call(d!) ?? d!),
                  const SizedBox(height: 12),
                  ...widget.actions(c, d!, load),
                ]),
              ),
      );
}

// ---------- Profil (commun à tous les rôles) ----------
class ProfilTab extends StatefulWidget {
  const ProfilTab({super.key});
  @override
  State<ProfilTab> createState() => _ProfilTabState();
}

class _ProfilTabState extends State<ProfilTab> {
  late final Map<String, TextEditingController> k;
  static const labels = {
    'prenom': 'Prénom', 'nom': 'Nom', 'email': 'Email', 'telephone': 'Téléphone', 'ville': 'Ville', 'quartier': 'Quartier',
    'repere': 'Adresse détaillée / repère', 'nom_exploitation': 'Nom de l’exploitation', 'localisation': 'Localisation du dépôt',
    'description': 'Description', 'vehicule': 'Type de véhicule',
  };
  @override
  void initState() {
    super.initState();
    final u = M(context.read<Auth>().user);
    final p = M(u[u['role']]);
    final extra = switch (u['role']) {
      'client' => ['ville', 'quartier', 'repere'],
      'producteur' => ['nom_exploitation', 'localisation', 'description'],
      'livreur' => ['vehicule'],
      _ => <String>[],
    };
    k = {for (final e in ['prenom', 'nom', 'email', 'telephone']) e: TextEditingController(text: '${u[e] ?? ''}'), for (final e in extra) e: TextEditingController(text: '${p[e] ?? ''}')};
  }

  Future<void> pw() async {
    final t = ctl(['a', 'b', 'c']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => AlertDialog(
        title: const Text('Changer le mot de passe'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: t['a'], obscureText: true, decoration: const InputDecoration(labelText: 'Mot de passe actuel')),
          TextField(controller: t['b'], obscureText: true, decoration: const InputDecoration(labelText: 'Nouveau (8 car. min)')),
          TextField(controller: t['c'], obscureText: true, decoration: const InputDecoration(labelText: 'Confirmer')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Valider'))],
      ),
    );
    if (ok != true || !mounted) return;
    await run(context, () => Api.i.put('/me/password', {'current_password': t['a']!.text, 'password': t['b']!.text, 'password_confirmation': t['c']!.text}), ok: 'Mot de passe modifié');
  }

  @override
  Widget build(BuildContext c) {
    final a = c.watch<Auth>();
    final u = M(a.user);
    final lv = M(u['livreur']);
    return Scaffold(
            appBar: AppBar(leading: backBtn(c), title: const Text('Mon compte')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(child: Chip(label: Text('${u['role']}'.toUpperCase()))),
        const StatutBanner(),
        if (u['role'] == 'livreur')
          SwitchListTile(title: const Text('Je suis disponible'), value: lv['disponible'] == true, onChanged: (v) => run(c, () => a.update({'disponible': v}))),
        const SizedBox(height: 8),
        for (final e in k.entries) tf(e.value, labels[e.key] ?? e.key, lines: e.key == 'repere' || e.key == 'description' ? 2 : 1),
        FilledButton.icon(icon: const Icon(Icons.save), label: const Text('Enregistrer'), onPressed: () => run(c, () => a.update({for (final e in k.entries) e.key: e.value.text.trim()}), ok: 'Profil mis à jour')),
        const SizedBox(height: 8),
        OutlinedButton.icon(icon: const Icon(Icons.lock), label: const Text('Changer le mot de passe'), onPressed: pw),
        const SizedBox(height: 8),
        OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: Colors.red), icon: const Icon(Icons.logout), label: const Text('Se déconnecter'), onPressed: () async {
            await a.logout();
            if (c.mounted) c.read<Favs>().load();
          }),
                ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.notifications),
          title: const Text('Mes notifications'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
        ),
      ]),
    );
  }
}

// ---------- Notifications (alerte sonore + liste) ----------
class NotifWatcher extends StatefulWidget {
  final Widget child;
  const NotifWatcher({super.key, required this.child});
  @override
  State<NotifWatcher> createState() => _NWState();
}

class _NWState extends State<NotifWatcher> {
  Timer? t;
  int dernier = -1;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 15), (_) => check());
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> check() async {
    if (Api.i.token == null) {
      dernier = -1;
      return;
    }
    try {
      final r = M((await Api.i.get('/notifications/non-lues'))['data']);
      final d = M(r['dernier']);
      final id = d.isEmpty ? 0 : n(d['id']).toInt();
      if (dernier == -1) {
        dernier = id;
        return;
      }
      if (id > dernier) {
        dernier = id;
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.heavyImpact();
        msgKey.currentState?.showSnackBar(SnackBar(
          duration: const Duration(seconds: 8),
          backgroundColor: Colors.green.shade800,
          content: Text('${d['titre']} : ${d['message']}', maxLines: 3, overflow: TextOverflow.ellipsis),
          action: SnackBarAction(
            label: 'Voir',
            textColor: Colors.white,
            onPressed: () => navKey.currentState?.push(MaterialPageRoute(builder: (_) => const NotificationsScreen())),
          ),
        ));
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext c) => widget.child;
}
// ---------- Favoris (visiteur : sur le téléphone, client : sur le compte) ----------
class Favs extends ChangeNotifier {
  Set<int> ids = {};
  List<Map<String, dynamic>> locaux = [];

  bool get connecte => Api.i.token != null;
  bool has(dynamic id) => ids.contains(n(id).toInt());

  Future<void> load() async {
    if (connecte) {
      try {
        final r = await Api.i.get('/favoris/ids');
        ids = {for (final x in (r['data'] as List)) n(x).toInt()};
      } catch (_) {
        ids = {};
      }
      locaux = [];
    } else {
      final s = (await SharedPreferences.getInstance()).getString('favoris_locaux');
      locaux = s == null ? [] : L(jsonDecode(s));
      ids = {for (final p in locaux) n(p['id']).toInt()};
    }
    notifyListeners();
  }

  Future<void> _saveLocal() async {
    (await SharedPreferences.getInstance()).setString('favoris_locaux', jsonEncode(locaux));
  }

  Future<void> toggle(BuildContext c, Map<String, dynamic> p) async {
    final id = n(p['id']).toInt();
    if (connecte) {
      if (c.read<Auth>().role != 'client') {
        snack(c, 'Seuls les clients peuvent utiliser les favoris.', err: true);
        return;
      }
      await run(c, () async {
        final r = await Api.i.post('/favoris/$id');
        if (M(r['data'])['favori'] == true) {
          ids.add(id);
        } else {
          ids.remove(id);
        }
        notifyListeners();
      });
    } else {
      if (ids.contains(id)) {
        ids.remove(id);
        locaux.removeWhere((e) => n(e['id']).toInt() == id);
      } else {
        ids.add(id);
        locaux.add(Map<String, dynamic>.from(p));
      }
      await _saveLocal();
      notifyListeners();
    }
  }

  Future<List<Map<String, dynamic>>> liste() async {
    if (connecte) return L((await Api.i.get('/favoris'))['data']);
    return List<Map<String, dynamic>>.from(locaux);
  }

  /// À la connexion : les favoris du visiteur sont transférés vers le compte client.
  Future<void> fusionner() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString('favoris_locaux');
    final loc = s == null ? <Map<String, dynamic>>[] : L(jsonDecode(s));
    if (loc.isNotEmpty && Api.i.token != null) {
      try {
        final r = await Api.i.get('/favoris/ids');
        final deja = {for (final x in (r['data'] as List)) n(x).toInt()};
        for (final f in loc) {
          final id = n(f['id']).toInt();
          if (!deja.contains(id)) await Api.i.post('/favoris/$id');
        }
        await p.remove('favoris_locaux');
      } catch (_) {}
    }
    await load();
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Notifications')),
        body: AsyncV<List<Map<String, dynamic>>>(
          loader: () async {
            final l = L((await Api.i.get('/notifications'))['data']);
            await Api.i.post('/notifications/lire');
            return l;
          },
          builder: (x, l, re) => RefreshIndicator(
            onRefresh: re,
            child: l.isEmpty
                ? ListView(children: const [Empty('Aucune notification')])
                : ListView(children: [
                    for (final m in l)
                      ListTile(
                        leading: Icon(m['lu'] == true ? Icons.notifications_none : Icons.notifications_active, color: Colors.green),
                        title: Text('${m['titre']}'),
                        subtitle: Text('${m['message']}\n${dt(m['created_at'])}'),
                        isThreeLine: true,
                      ),
                      
                  ]),
                  
          ),
        ),
      );
}

