import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'core.dart';
import 'visitor.dart';

class InscriptionScreen extends StatefulWidget {
  /// Profil sélectionné à l'ouverture : 'client', 'producteur' ou 'livreur'.
  final String roleInitial;
  final bool checkout;

  /// true si on arrive depuis la page de connexion (« Se connecter » revient alors en arrière).
  final bool depuisConnexion;

  const InscriptionScreen({super.key, this.roleInitial = 'client', this.checkout = false, this.depuisConnexion = false});

  @override
  State<InscriptionScreen> createState() => _InscriptionState();
}

class _InscriptionState extends State<InscriptionScreen> {
  static const _vert = kVert;

  // Les trois profils proposés : (code, titre, description courte)
  static const profils = [
    ('client', 'Client', 'j’achète des produits'),
    ('producteur', 'Producteur', 'je vends mes récoltes'),
    ('livreur', 'Livreur', 'je livre les commandes'),
  ];

  static const docLabels = {
    'carte_identite': 'Carte d’identité',
    'photo_identite': 'Photo d’identité',
    'photo_exploitation': 'Photo de l’exploitation',
    'carte_producteur': 'Carte de producteur (facultatif)',
    'papiers_vehicule': 'Papiers du véhicule',
    'carte_livreur': 'Carte de livreur (facultatif)',
  };

  late String role = widget.roleInitial;

  // Un contrôleur par champ, créés une seule fois : changer de profil ne vide pas ce qui est déjà saisi.
  final k = ctl([
    'prenom', 'nom', 'email', 'telephone',
    'ville', 'quartier', 'repere',
    'nom_exploitation', 'localisation', 'description',
    'vehicule',
    'password', 'password_confirmation',
  ]);
  final files = <String, XFile>{};
  bool cache = true, busy = false;
  String? province;
  String typeVehicule = 'MOTO';

  Widget _liste(String label, String? valeur, Map<String, String> choix, ValueChanged<String?> changer, {String? aide}) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DropdownButtonFormField<String>(
          initialValue: valeur,
          isExpanded: true,
          decoration: InputDecoration(labelText: label, helperText: aide, helperMaxLines: 2, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
          items: [for (final e in choix.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: changer,
        ),
      );

  /// Champs propres à chaque profil.
  List<String> get extra => switch (role) {
        'client' => ['ville', 'quartier', 'repere'],
        'producteur' => ['nom_exploitation', 'ville', 'localisation', 'description'],
        _ => ['vehicule'],
      };

  /// Documents demandés à chaque profil (les clients n'en fournissent pas).
  List<String> get docs => switch (role) {
        'producteur' => ['carte_identite', 'photo_identite', 'photo_exploitation', 'carte_producteur'],
        'livreur' => ['carte_identite', 'photo_identite', 'papiers_vehicule', 'carte_livreur'],
        _ => [],
      };

  String get intro => role == 'client'
      ? 'Créez votre compte pour commander des produits frais et suivre vos livraisons.'
      : 'Votre profil est vérifié avant l’activation : l’administrateur contrôle vos documents puis valide votre compte.';

  @override
  void dispose() {
    for (final c in k.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    // Champs obligatoires (la description du producteur est facultative)
    for (final f in ['prenom', 'nom', 'email', 'telephone', ...extra.where((e) => e != 'description'), 'password']) {
      if (k[f]!.text.trim().isEmpty) return snack(context, 'Champ obligatoire : ${_label(f)}', err: true);
    }
    if (k['password']!.text.length < 8) return snack(context, 'Le mot de passe doit contenir au moins 8 caractères', err: true);
    if (k['password']!.text != k['password_confirmation']!.text) return snack(context, 'Les mots de passe ne correspondent pas', err: true);
    if (role != 'client' && province == null) return snack(context, 'Choisissez votre province', err: true);
    for (final d in docs.where((d) => d != 'carte_producteur' && d != 'carte_livreur')) {
      if (files[d] == null) return snack(context, 'Document manquant : ${docLabels[d]}', err: true);
    }

    // On n'envoie que les champs et documents du profil choisi.
    final champs = {
      'role': role,
      for (final f in ['prenom', 'nom', 'email', 'telephone', ...extra, 'password', 'password_confirmation']) f: k[f]!.text.trim(),
      if (role != 'client') 'province': province!,
      if (role == 'livreur') 'type_vehicule': typeVehicule,
    };
    final fichiers = {for (final d in docs) if (files[d] != null) d: files[d]!};

    setState(() => busy = true);
    String? msg;
    final ok = await run(context, () async => msg = await context.read<Auth>().register(champs, fichiers));
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) {
      final m = ScaffoldMessenger.of(context);
      afterAuth(context, widget.checkout);
      m.showSnackBar(SnackBar(content: Text(msg ?? 'Compte créé'), backgroundColor: kVert));
    }
  }

  static String _label(String f) => const {
        'prenom': 'Prénom', 'nom': 'Nom', 'email': 'Adresse e-mail', 'telephone': 'Téléphone',
        'ville': 'Ville', 'quartier': 'Quartier', 'repere': 'Adresse détaillée',
        'nom_exploitation': 'Nom de l’exploitation', 'localisation': 'Localisation du dépôt',
        'vehicule': 'Mon véhicule', 'password': 'Mot de passe',
      }[f] ?? f;

  @override
  Widget build(BuildContext c) => Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(title: const Text('Inscription')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Créer un compte', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(intro, style: TextStyle(fontSize: 15, color: kGris, height: 1.45)),
                  const SizedBox(height: 24),

                  // ---------- Choix du profil ----------
                  const Text('Vous êtes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (var i = 0; i < profils.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: _CarteProfil(
                            titre: profils[i].$2,
                            texte: profils[i].$3,
                            choisi: role == profils[i].$1,
                            onTap: () => setState(() => role = profils[i].$1),
                          ),
                        ),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 28),

                  // ---------- Informations communes ----------
                  Row(children: [
                    Expanded(child: _Champ('Prénom', k['prenom']!)),
                    const SizedBox(width: 12),
                    Expanded(child: _Champ('Nom', k['nom']!)),
                  ]),
                  _Champ('Adresse e-mail', k['email']!, type: TextInputType.emailAddress, hint: 'exemple@gmail.com'),
                  _Champ('Téléphone', k['telephone']!, type: TextInputType.phone, hint: '077 00 00 00'),

                  // ---------- Champs selon le profil ----------
                  if (role == 'client') ...[
                    Row(children: [
                      Expanded(child: _Champ('Ville', k['ville']!, hint: 'Libreville')),
                      const SizedBox(width: 12),
                      Expanded(child: _Champ('Quartier', k['quartier']!, hint: 'Louis, PK7…')),
                    ]),
                    _Champ('Adresse détaillée', k['repere']!, lignes: 3, hint: 'Ex : près du bar Guinness, maison à la peinture bleue'),
                  ],
                  if (role == 'producteur') ...[
                    _Champ('Nom de l’exploitation', k['nom_exploitation']!, hint: 'Ex : Coopérative les Jardins d’Akanda'),
                    _Champ('Ville', k['ville']!, hint: 'Ex : Libreville, Oyem, Franceville…'),
                    _liste('Province', province, {for (final p in provinces) p: p}, (v) => setState(() => province = v),
                        aide: 'Vos commandes sont livrées par les livreurs de votre province.'),
                    _Champ('Localisation du dépôt', k['localisation']!, hint: 'Quartier ou village de l’exploitation'),
                    _Champ('Description (facultatif)', k['description']!, lignes: 3, hint: 'Ce que vous cultivez, vos méthodes…'),
                  ],
                  if (role == 'livreur') ...[
                    _liste('Type de véhicule', typeVehicule, typesVehicule, (v) => setState(() => typeVehicule = v ?? 'MOTO'),
                        aide: 'Les commandes en gros (sacs…) vont aux livreurs qui ont un véhicule.'),
                    _Champ('Mon véhicule', k['vehicule']!, hint: 'Ex : moto Haojue, Toyota Hilux…'),
                    _liste('Province où je livre', province, {for (final p in provinces) p: p}, (v) => setState(() => province = v),
                        aide: 'Vous livrez uniquement les producteurs de votre province.'),
                  ],

                  // ---------- Documents (producteur / livreur) ----------
                  if (docs.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    const Text('Documents', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('Vérifiés par l’administrateur, jamais affichés publiquement.', style: TextStyle(fontSize: 13, color: kGris)),
                    const SizedBox(height: 8),
                    for (final d in docs) PickBox(d, docLabels[d]!, files, key: ValueKey('$role-$d')),
                    const SizedBox(height: 16),
                  ],

                  // ---------- Mot de passe ----------
                  _Champ('Mot de passe', k['password']!,
                      cache: cache,
                      hint: '8 caractères minimum',
                      suffix: IconButton(
                        icon: Icon(cache ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => cache = !cache),
                      )),
                  _Champ('Confirmer le mot de passe', k['password_confirmation']!, cache: cache),

                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: busy ? null : submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: _vert,
                        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      child: busy
                          ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text(role == 'client' ? 'Créer mon compte' : 'Envoyer ma demande'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                      const Text('Déjà un compte ?'),
                      TextButton(
                        onPressed: () => widget.depuisConnexion
                            ? Navigator.pop(c)
                            : Navigator.pushReplacement(c, MaterialPageRoute(builder: (_) => LoginScreen(checkout: widget.checkout))),
                        child: const Text('Se connecter', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

// ---------- Carte de choix du profil ----------
class _CarteProfil extends StatelessWidget {
  final String titre, texte;
  final bool choisi;
  final VoidCallback onTap;
  const _CarteProfil({required this.titre, required this.texte, required this.choisi, required this.onTap});

  @override
  Widget build(BuildContext c) {
    const vert = kVert;
    return Material(
      color: choisi ? kVertClair : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: choisi ? vert : kBord, width: choisi ? 2 : 1.5),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titre, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: choisi ? vert : kSombre)),
            const SizedBox(height: 4),
            Text(texte, style: TextStyle(fontSize: 13, color: kGris, height: 1.3)),
          ]),
        ),
      ),
    );
  }
}

// ---------- Champ de saisie avec le libellé au-dessus ----------
class _Champ extends StatelessWidget {
  final String label;
  final TextEditingController ctrl;
  final String? hint;
  final int lignes;
  final bool cache;
  final TextInputType? type;
  final Widget? suffix;
  const _Champ(this.label, this.ctrl, {this.hint, this.lignes = 1, this.cache = false, this.type, this.suffix});

  @override
  Widget build(BuildContext c) {
    OutlineInputBorder bord(Color couleur, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: couleur, width: w));
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        TextField(
          controller: ctrl,
          obscureText: cache,
          maxLines: cache ? 1 : lignes,
          keyboardType: type,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: kGris),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            suffixIcon: suffix,
            enabledBorder: bord(kBord),
            focusedBorder: bord(kVert, 2),
          ),
        ),
      ]),
    );
  }
}