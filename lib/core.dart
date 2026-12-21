import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'suivi.dart';
import 'echanges.dart';

// Adresse de l'API. Par défaut : émulateur Android (10.0.2.2 = le PC vu depuis l'émulateur).
// Pour un vrai téléphone, on la donne à la compilation :
//   flutter build apk --release --dart-define=API_URL=http://<IP-du-PC>:8000/api/v1
// Chrome / Windows : --dart-define=API_URL=http://127.0.0.1:8000/api/v1
const apiParDefaut = String.fromEnvironment(
  'API_URL',
  defaultValue: 'https://produits-vivriers.195-110-35-193.sslip.io/api/v1',
);

/// Adresse actuelle de l'API. Elle est trouvée toute seule : le PC qui héberge l'API
/// (script demarrer.ps1) publie l'adresse du tunnel sur ntfy.sh, et l'appli la lit ici.
/// Aucun réglage à faire dans l'appli, même quand l'adresse du tunnel change.
String baseUrl = apiParDefaut;

/// Canal ntfy.sh où le PC publie l'adresse du tunnel (doit être le même que dans demarrer.ps1).
const canalAdresse = 'produits-vivriers-api-fe1378e63c15ff76';

/// À appeler au démarrage : reprend la dernière adresse connue, puis va chercher la plus récente.
Future<void> chargerAdresseApi() async {
  baseUrl = apiParDefaut;
}

/// Nettoie une adresse : espaces, « / » final, « /api/v1 » ajouté si absent.
String normaliserAdresseApi(String brut) {
  var u = brut.trim();
  while (u.endsWith('/')) {
    u = u.substring(0, u.length - 1);
  }
  if (u.isEmpty) return u;
  if (!u.startsWith('http://') && !u.startsWith('https://')) u = 'https://$u';
  if (!u.endsWith('/api/v1')) u = '$u/api/v1';
  return u;
}

/// L'ancien tunnel n'est plus utilisé : l'adresse ne change plus toute seule.
Future<bool> actualiserAdresseApi() async => false;

final navKey = GlobalKey<NavigatorState>();

/// Sur un grand écran (ordinateur), le contenu prend la largeur de l'écran jusqu'à 1100 px,
/// centré : les grilles affichent plus de colonnes, sans que tout devienne géant.
class FormatEcran extends StatelessWidget {
  final Widget child;
  const FormatEcran({super.key, required this.child});
  static const largeurMax = 1100.0;

  @override
  Widget build(BuildContext c) {
    final mq = MediaQuery.of(c);
    if (mq.size.width <= largeurMax) return child;
    return ColoredBox(
      color: kFond,
      child: Center(
        child: SizedBox(
          width: largeurMax,
          child: MediaQuery(
            data: mq.copyWith(size: Size(largeurMax, mq.size.height)),
            child: child,
          ),
        ),
      ),
    );
  }
}

// ---------- Charte graphique « Vivrier » ----------
// Une seule couleur principale (vert feuille) pour tout ce qui se touche : boutons, onglets,
// liens, sélections. Une couleur d'accent (mangue) réservée aux mises en avant : promos,
// étoiles, pastilles. Fond clair légèrement vert, cartes blanches arrondies.
// Couleurs du drapeau du Gabon : vert (forêt), jaune (soleil), bleu (mer).
const kVert = Color(
  0xFF00613A,
); // vert forêt foncé // principal : boutons, sélection, barres de titre
const kVertVif = Color(0xFF007A48);
const kVertFonce = Color(0xFF004229); // prix, textes forts
const kVertClair = Color(0xFFDCEBE2); // fonds de sélection
const kAccent = Color(
  0xFFC99A00,
); // jaune foncé (moutarde) // jaune : promos, étoiles, pastilles, bouton filtres
const kAccentFonce = Color(0xFF6B5200); // jaune lisible sur fond clair
const kAccentClair = Color(0xFFF8ECC4);
const kBleu = Color(
  0xFF1C4A8A,
); // bleu foncé // bleu : actions secondaires, liens
const kBleuFonce = Color(0xFF12315C);
const kBleuClair = Color(0xFFDDE5F1);
const kRouge = Color(0xFFDC2626); // erreurs, suppressions, favoris
const kRougeClair = Color(0xFFFDECEC);
const kFond = Color(0xFFF4F7F2);
const kBord = Color(0xFFE2E8E0);
const kGris = Color(0xFF4B5750);
const kSombre = Color(0xFF080D0A);
const kFondImage = Color(0xFFEEF4EC);

/// Dégradé de l'identité : en-têtes, barres de titre, grandes cartes.
const kDegrade = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [kVert, kVert, kBleu],
  stops: [0, .45, 1],
);

/// Ombre très légère commune aux cartes et boutons blancs.
const kOmbre = [
  BoxShadow(color: Color(0x14102A33), blurRadius: 18, offset: Offset(0, 6)),
];

ThemeData appTheme() {
  final cs = ColorScheme.fromSeed(
    seedColor: kVert,
    primary: kVert,
    onPrimary: Colors.white,
    primaryContainer: kVertClair,
    onPrimaryContainer: kVertFonce,
    secondary: kBleu,
    onSecondary: Colors.white,
    secondaryContainer: kBleuClair,
    onSecondaryContainer: kBleuFonce,
    tertiary: kAccent,
    onTertiary: kSombre,
    error: kRouge,
    surface: Colors.white,
    onSurface: kSombre,
    surfaceContainerHighest: kFond,
    outline: kBord,
  );
  OutlineInputBorder bord(Color couleur, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: couleur, width: w),
  );
  final base = ThemeData(useMaterial3: true, colorScheme: cs);
  final texte = GoogleFonts.poppinsTextTheme(
    base.textTheme,
  ).apply(bodyColor: kSombre, displayColor: kSombre);
  const forme = StadiumBorder();
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    fontFamily: GoogleFonts.poppins().fontFamily,
    textTheme: texte.copyWith(
      titleLarge: texte.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -.2,
      ),
      titleMedium: texte.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      bodySmall: texte.bodySmall?.copyWith(color: kGris),
    ),
    scaffoldBackgroundColor: kFond,
    canvasColor: kFond,
    dividerTheme: const DividerThemeData(color: kBord, thickness: 1),
    iconTheme: const IconThemeData(color: kSombre, size: 22),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      },
    ),
    // Barre de titre verte, texte blanc : l'identité se voit sur chaque écran.
    appBarTheme: const AppBarTheme(
      backgroundColor: kVert,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 2,
      shadowColor: Color(0x33163A22),
      centerTitle: true,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      titleTextStyle: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
      iconTheme: IconThemeData(color: Colors.white, size: 22),
      actionsIconTheme: IconThemeData(color: Colors.white, size: 22),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: Colors.white,
      unselectedLabelColor: Color(0xCCFFFFFF),
      indicatorColor: Colors.white,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: Colors.transparent,
      labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      unselectedLabelStyle: TextStyle(
        fontWeight: FontWeight.w500,
        fontSize: 14,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shadowColor: const Color(0x1F163A22),
      elevation: 2,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: kVert,
      titleTextStyle: TextStyle(
        color: kSombre,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
      subtitleTextStyle: TextStyle(color: kGris, fontSize: 13),
    ),
    // Boutons : pilule verte pleine (action principale), contour vert (secondaire),
    // pilule vert clair (action douce : « Voir tout », « Annuler », liens).
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kVert,
        foregroundColor: Colors.white,
        disabledBackgroundColor: kBord,
        disabledForegroundColor: kGris,
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: forme,
        elevation: 3,
        shadowColor: const Color(0x5500613A),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 15,
          letterSpacing: .2,
        ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: kVert,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 52),
        shape: forme,
        elevation: 3,
        shadowColor: const Color(0x5515803D),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: forme,
        foregroundColor: kBleu,
        backgroundColor: Colors.white,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        side: const BorderSide(color: kBleu, width: 1.4),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: kBleu,
        backgroundColor: kBleuClair,
        shape: forme,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(highlightColor: kVertClair),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: kVert,
      foregroundColor: Colors.white,
      elevation: 4,
      shape: StadiumBorder(),
      extendedTextStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (e) => e.contains(WidgetState.selected) ? kVert : Colors.white,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (e) => e.contains(WidgetState.selected) ? Colors.white : kSombre,
        ),
        iconColor: WidgetStateProperty.resolveWith(
          (e) => e.contains(WidgetState.selected) ? Colors.white : kSombre,
        ),
        side: const WidgetStatePropertyAll(BorderSide(color: kBord)),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (e) => e.contains(WidgetState.selected) ? Colors.white : kGris,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (e) => e.contains(WidgetState.selected) ? kVert : kBord,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (e) => e.contains(WidgetState.selected) ? kVert : Colors.white,
      ),
      checkColor: const WidgetStatePropertyAll(Colors.white),
      side: const BorderSide(color: kGris, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (e) => e.contains(WidgetState.selected) ? kVert : kGris,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: bord(kBord),
      enabledBorder: bord(kBord),
      focusedBorder: bord(kVert, 1.8),
      errorBorder: bord(kRouge),
      focusedErrorBorder: bord(kRouge, 1.8),
      labelStyle: const TextStyle(color: kGris),
      floatingLabelStyle: const TextStyle(
        color: kVert,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: const TextStyle(color: kGris),
      prefixIconColor: kGris,
      suffixIconColor: kGris,
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: kVert,
      disabledColor: kBord,
      checkmarkColor: Colors.white,
      side: BorderSide(color: kBord),
      shape: StadiumBorder(),
      labelStyle: TextStyle(
        color: kSombre,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
      secondaryLabelStyle: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
        fontSize: 13,
      ),
      iconTheme: IconThemeData(color: kVert, size: 18),
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: kSombre,
      contentTextStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w500,
      ),
      actionTextColor: kAccent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: kSombre,
      ),
      contentTextStyle: const TextStyle(
        fontSize: 14.5,
        color: kSombre,
        height: 1.4,
      ),
      iconColor: kVert,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: kBord,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: const TextStyle(
        color: kSombre,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
    ),
    badgeTheme: const BadgeThemeData(
      backgroundColor: kAccent,
      textColor: kSombre,
      textStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: kVert,
      linearTrackColor: kVertClair,
      circularTrackColor: Colors.transparent,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: kVertClair,
      indicatorShape: const StadiumBorder(),
      elevation: 0,
      height: 70,
      iconTheme: WidgetStateProperty.resolveWith(
        (e) => IconThemeData(
          size: 24,
          color: e.contains(WidgetState.selected) ? kVert : kGris,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (e) => TextStyle(
          fontSize: 12,
          fontWeight: e.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: e.contains(WidgetState.selected) ? kVert : kGris,
        ),
      ),
    ),
  );
}

final msgKey = GlobalKey<ScaffoldMessengerState>();

// ---------- Cache des réponses de l'API ----------
// Les listes déjà chargées (produits, catégories) sont gardées en mémoire et sur le téléphone :
// l'écran s'affiche tout de suite avec elles, puis l'appli vérifie en arrière-plan s'il y a du nouveau.
class CacheApi {
  static final _memoire = <String, Map<String, dynamic>>{};

  static String cle(String chemin, [Map<String, dynamic>? params]) {
    final p = {...?params}..removeWhere((_, v) => v == null || '$v'.isEmpty);
    final cles = p.keys.toList()..sort();
    return '$chemin?${cles.map((k) => '$k=${p[k]}').join('&')}';
  }

  /// Réponse déjà connue (mémoire, sinon stockage du téléphone), ou null.
  static Future<Map<String, dynamic>?> lire(String cle) async {
    final m = _memoire[cle];
    if (m != null) return m;
    final s = (await SharedPreferences.getInstance()).getString('cache:$cle');
    if (s == null) return null;
    try {
      return _memoire[cle] = M(jsonDecode(s));
    } catch (_) {
      return null;
    }
  }

  /// Version synchrone (mémoire seulement) : pour afficher sans attendre.
  static Map<String, dynamic>? immediat(String cle) => _memoire[cle];

  /// Efface tout le cache (après un changement d'adresse du serveur).
  static Future<void> vider() async {
    _memoire.clear();
    final prefs = await SharedPreferences.getInstance();
    for (final k
        in prefs.getKeys().where((k) => k.startsWith('cache:')).toList()) {
      await prefs.remove(k);
    }
  }

  static Future<void> ecrire(
    String cle,
    Map<String, dynamic> valeur, {
    bool disque = true,
  }) async {
    _memoire[cle] = valeur;
    if (disque)
      (await SharedPreferences.getInstance()).setString(
        'cache:$cle',
        jsonEncode(valeur),
      );
  }
}

// ---------- Utilitaires ----------
num n(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;
Map<String, dynamic> M(dynamic x) =>
    x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{};
List<Map<String, dynamic>> L(dynamic x) =>
    (x is List ? x : []).map((e) => M(e)).toList();
String nm(dynamic u) =>
    u == null ? '' : '${u['prenom'] ?? ''} ${u['nom'] ?? ''}'.trim();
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

/// Date seule : 20/01/2027.
String jour(dynamic s) {
  final d = DateTime.tryParse('${s ?? ''}');
  if (d == null) return '';
  String t(int x) => x.toString().padLeft(2, '0');
  return '${t(d.day)}/${t(d.month)}/${d.year}';
}

const modes = {
  'AIRTEL_MONEY': 'Airtel Money',
  'MOOV_MONEY': 'Moov Money',
  'CARTE_BANCAIRE': 'Carte bancaire',
  'ESPECES': 'Espèces à la livraison',
};
const lib = {
  'EN_ATTENTE_PAIEMENT': 'À payer',
  'PAYEE': 'Payée',
  'EN_PREPARATION': 'En préparation',
  'PRETE_A_LIVRER': 'Prête à livrer',
  'EN_LIVRAISON': 'En livraison',
  'LIVREE': 'Livrée',
  'ECHOUEE': 'Échouée',
  'ANNULEE': 'Annulée',
  'EN_ATTENTE': 'En attente',
  'ASSIGNEE': 'Assignée',
  'ACCEPTEE': 'Acceptée',
  'EN_COURS': 'En cours',
  'VALIDE': 'Validé',
  'REJETE': 'Rejeté',
  'ACCEPTE': 'Accepté',
  'REFUSE': 'Refusé',
  'REMBOURSE': 'Remboursé',
  'DEMANDE': 'En examen',
};
const creneaux = {
  'IMMEDIAT': 'Dès que possible',
  'APRES_MIDI': 'Cet après-midi',
  'LENDEMAIN_MATIN': 'Demain matin',
};

/// Les 9 provinces du Gabon : un livreur ne livre que dans la province du producteur.
const provinces = [
  'Estuaire',
  'Haut-Ogooué',
  'Moyen-Ogooué',
  'Ngounié',
  'Nyanga',
  'Ogooué-Ivindo',
  'Ogooué-Lolo',
  'Ogooué-Maritime',
  'Woleu-Ntem',
];
const typesVehicule = {
  'MOTO': 'Moto (petites commandes)',
  'VOITURE': 'Voiture, pick-up ou camion (commandes en gros)',
};
const modesVente = {
  'DETAIL': 'Au détail',
  'GROS': 'En gros',
  'LES_DEUX': 'En gros et au détail',
};

/// Numéro de téléphone réduit à ses chiffres, sans l'indicatif 241 ni le 0 de tête.
String _chiffresTel(String? t) {
  var d = (t ?? '').replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('241')) d = d.substring(3);
  return d.replaceFirst(RegExp(r'^0+'), '');
}

/// true si ce numéro est celui de la personne connectée (on ne s'appelle pas soi-même).
bool estMonNumero(BuildContext c, String? tel) {
  final moi = _chiffresTel('${M(c.read<Auth>().user)['telephone'] ?? ''}');
  return moi.isNotEmpty && moi == _chiffresTel(tel);
}

// ---------- Logo de l'application : « VGO », et en petit « VivriersGo » ----------
class LogoVGO extends StatelessWidget {
  final double taille;

  /// true sur fond vert (logo blanc), false sur fond blanc.
  final bool surVert;
  final bool avecNom;
  const LogoVGO({
    super.key,
    this.taille = 44,
    this.surVert = false,
    this.avecNom = true,
  });
  @override
  Widget build(BuildContext c) {
    final fond = surVert ? Colors.white : kVert;
    final texte = surVert ? kVert : Colors.white;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: taille,
          height: taille,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fond,
            borderRadius: BorderRadius.circular(taille * .3),
            boxShadow: kOmbre,
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'V',
                  style: TextStyle(color: texte),
                ),
                const TextSpan(
                  text: 'GO',
                  style: TextStyle(color: kAccent),
                ),
              ],
            ),
            style: TextStyle(
              fontSize: taille * .36,
              fontWeight: FontWeight.w900,
              letterSpacing: .3,
              height: 1,
            ),
          ),
        ),
        if (avecNom) ...[
          SizedBox(height: taille * .06),
          Text(
            'VivriersGo',
            style: TextStyle(
              fontSize: (taille * .22).clamp(9, 14).toDouble(),
              fontWeight: FontWeight.w700,
              color: surVert ? Colors.white : kVertFonce,
            ),
          ),
        ],
      ],
    );
  }
}

void snack(BuildContext c, String m, {bool err = false}) {
  ScaffoldMessenger.of(c).hideCurrentSnackBar();
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

Future<bool> run(
  BuildContext c,
  Future<void> Function() f, {
  String? ok,
}) async {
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

Future<void> call(
  BuildContext c,
  Future<void> Function() f,
  Future<void> Function() reload,
  String ok,
) async {
  if (await run(c, f, ok: ok)) await reload();
}

Future<String?> askText(
  BuildContext c,
  String title, {
  String? label,
  String? initial,
}) {
  final t = TextEditingController(text: initial);
  return showDialog<String>(
    context: c,
    builder: (x) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: t,
        autofocus: true,
        decoration: InputDecoration(labelText: label),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(x),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(x, t.text.trim()),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext c, String m) async =>
    await showDialog<bool>(
      context: c,
      builder: (x) => AlertDialog(
        content: Text(m),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(x, false),
            child: const Text('Non'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(x, true),
            child: const Text('Oui'),
          ),
        ],
      ),
    ) ??
    false;

Widget tf(
  TextEditingController c,
  String l, {
  bool obscure = false,
  int lines = 1,
  TextInputType? type,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: TextField(
    controller: c,
    obscureText: obscure,
    maxLines: lines,
    keyboardType: type,
    decoration: InputDecoration(
      labelText: l,
      border: const OutlineInputBorder(),
    ),
  ),
);
Map<String, TextEditingController> ctl(List<String> k) => {
  for (final e in k) e: TextEditingController(),
};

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
  Future<void> load() async =>
      token = (await SharedPreferences.getInstance()).getString('token');
  Future<void> setToken(String? t) async {
    token = t;
    final p = await SharedPreferences.getInstance();
    t == null ? await p.remove('token') : await p.setString('token', t);
  }

  Map<String, String> get h => {
    'Accept': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };
  Uri u(String p, [Map<String, dynamic>? q]) {
    final m = <String, String>{};
    q?.forEach((k, v) {
      if (v != null && '$v'.isNotEmpty) m[k] = '$v';
    });
    return Uri.parse(
      '$baseUrl$p',
    ).replace(queryParameters: m.isEmpty ? null : m);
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

  /// Envoie la requête. Si le tunnel est coupé un instant (erreur 530 ou 502 de Cloudflare :
  /// la requête n'a pas atteint le serveur) ou si la connexion échoue, on attend un peu,
  /// on vérifie si l'adresse du tunnel a changé, et on réessaie (4 essais en tout).
  Future<dynamic> _s(Future<http.Response> Function() f) async {
    const coupures = {502, 530};
    for (var essai = 1; ; essai++) {
      final dernier = essai >= 4;
      try {
        final r = await f().timeout(const Duration(seconds: 30));
        if (coupures.contains(r.statusCode) && !dernier) {
          await Future.delayed(Duration(seconds: essai * 2));
          await actualiserAdresseApi();
          continue;
        }
        if (coupures.contains(r.statusCode)) {
          throw ApiError(
            'Le serveur est momentanément injoignable. Réessayez dans un instant.',
            r.statusCode,
          );
        }
        return _r(r);
      } on TimeoutException {
        throw ApiError('Le serveur ne répond pas.');
      } on http.ClientException {
        if (dernier)
          throw ApiError(
            'Serveur injoignable. Vérifiez votre connexion internet puis réessayez.',
          );
        await Future.delayed(Duration(seconds: essai * 2));
        await actualiserAdresseApi();
      }
    }
  }

  Map<String, String> get hj => {...h, 'Content-Type': 'application/json'};
  Future<dynamic> get(String p, [Map<String, dynamic>? q]) =>
      _s(() => http.get(u(p, q), headers: h));
  Future<dynamic> post(String p, [Map<String, dynamic>? b]) =>
      _s(() => http.post(u(p), headers: hj, body: jsonEncode(b ?? {})));
  Future<dynamic> put(String p, [Map<String, dynamic>? b]) =>
      _s(() => http.put(u(p), headers: hj, body: jsonEncode(b ?? {})));
  Future<dynamic> patch(String p, [Map<String, dynamic>? b]) =>
      _s(() => http.patch(u(p), headers: hj, body: jsonEncode(b ?? {})));
  Future<dynamic> delete(String p) => _s(() => http.delete(u(p), headers: h));
  Future<dynamic> multi(
    String p,
    Map<String, String> f, [
    Map<String, XFile> files = const {},
  ]) => _s(() async {
    final rq = http.MultipartRequest('POST', u(p))
      ..headers.addAll(h)
      ..fields.addAll(f);
    for (final e in files.entries) {
      rq.files.add(
        http.MultipartFile.fromBytes(
          e.key,
          await e.value.readAsBytes(),
          filename: e.value.name,
        ),
      );
    }
    return http.Response.fromStream(await rq.send());
  });
  Future<Uint8List> bytes(String p) async {
    try {
      final r = await http.get(u(p), headers: h);
      if (r.statusCode != 200)
        throw ApiError('Document introuvable', r.statusCode);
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

  Future<void> login(String id, String pw) async =>
      _ok(await Api.i.post('/login', {'identifiant': id, 'password': pw}));
  Future<String> register(
    Map<String, String> f,
    Map<String, XFile> files,
  ) async {
    final r = await Api.i.multi('/register', f, files);
    await _ok(r);
    return '${r['message']}';
  }

  Future<void> update(Map<String, dynamic> d) async {
    user = M((await Api.i.put('/me', d))['data']);
    notifyListeners();
  }

  /// Remplace les infos du compte (après une vérification de code, par ex.).
  void rafraichir(Map<String, dynamic> u) {
    user = u;
    notifyListeners();
  }

  /// Compte supprimé côté serveur : on oublie la session sur le téléphone.
  Future<void> oublier() async {
    await Api.i.setToken(null);
    user = null;
    notifyListeners();
  }

  Future<void> logout() async {
    // La requête part avec le jeton actuel ; on n'attend pas la réponse du serveur.
    unawaited(Api.i.post('/logout').catchError((_) => null));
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
    SharedPreferences.getInstance().then(
      (p) => p.setString('cart2', jsonEncode({'items': items, 'packs': packs})),
    );
    notifyListeners();
  }

  String keyOf(Map i) =>
      '${i['id']}-${i['option_id'] ?? 0}-${i['gros'] == true ? 1 : 0}';

  /// gros : achat en gros (sacs…). Un produit vendu uniquement en gros est toujours acheté en gros.
  void add(Map p, int q, {Map? option, bool gros = false}) {
    final mode = '${p['mode_vente'] ?? 'DETAIL'}';
    final enGros = mode == 'GROS' || (mode == 'LES_DEUX' && gros);
    final deuxPrix = mode == 'LES_DEUX' && enGros;
    final contenance = deuxPrix
        ? (n(p['contenance_gros']).toInt() < 1
              ? 1
              : n(p['contenance_gros']).toInt())
        : 1;
    final stock = n(p['stock']).toInt() ~/ contenance;
    final oid = enGros || option == null ? null : option['id'];
    final k = '${p['id']}-${oid ?? 0}-${enGros ? 1 : 0}';
    final i = items.indexWhere((e) => keyOf(e) == k);
    if (i >= 0) {
      items[i]['qty'] = (n(items[i]['qty']) + q)
          .clamp(1, stock < 1 ? 1 : stock)
          .toInt();
    } else {
      items.add({
        'id': p['id'],
        'nom': p['nom'],
        'photo': p['photo_url'],
        'stock': stock,
        'qty': q,
        'gros': enGros,
        'unite': deuxPrix ? (p['unite_gros'] ?? 'lot') : p['unite'],
        'prix': deuxPrix
            ? n(p['prix_gros'])
            : (oid == null
                  ? n(p['prix_unitaire'])
                  : n(option!['prix_unitaire'])),
        'option_id': oid,
        'option_label': enGros ? 'en gros' : option?['libelle'],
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
      packs.add({
        'id': pk['id'],
        'nom': pk['nom'],
        'prix': n(pk['prix']),
        'qty': q,
      });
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
      items.fold<num>(0, (a, e) => a + n(e['prix']) * n(e['qty'])) +
      packs.fold<num>(0, (a, e) => a + n(e['prix']) * n(e['qty']));
  int get count =>
      items.fold<int>(0, (a, e) => a + n(e['qty']).toInt()) +
      packs.fold<int>(0, (a, e) => a + n(e['qty']).toInt());

  Map<String, dynamic> payload() => {
    'items': [
      for (final i in items)
        {
          'produit_id': i['id'],
          'quantite': i['qty'],
          if (i['option_id'] != null) 'option_id': i['option_id'],
          if (i['gros'] == true) 'gros': true,
        },
    ],
    'packs': [
      for (final p in packs) {'pack_id': p['id'], 'quantite': p['qty']},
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
    final (fond, texte) = switch (s) {
      'LIVREE' || 'VALIDE' || 'ACCEPTE' || 'PAYEE' => (kVertClair, kVertFonce),
      'ANNULEE' || 'ECHOUEE' || 'REFUSE' || 'REJETE' => (kRougeClair, kRouge),
      _ => (kAccentClair, kAccentFonce),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label ?? lib[s] ?? s,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: texte,
        ),
      ),
    );
  }
}

class Img extends StatelessWidget {
  final String? url;
  final double h, w;
  const Img(this.url, {super.key, this.h = 64, this.w = 64});
  @override
  Widget build(BuildContext c) {
    final ph = SizedBox(height: h, width: w);
    return url == null
        ? ph
        : CachedNetworkImage(
            imageUrl: url!,
            height: h,
            width: w,
            fit: BoxFit.cover,
            memCacheWidth: 300,
            errorWidget: (_, _, _) => ph,
          );
  }
}

class Empty extends StatelessWidget {
  final String m;
  const Empty(this.m, {super.key});
  @override
  Widget build(BuildContext c) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            m,
            textAlign: TextAlign.center,
            style: const TextStyle(color: kGris, fontSize: 14.5, height: 1.4),
          ),
        ],
      ),
    ),
  );
}

class ErrV extends StatelessWidget {
  final String m;
  final VoidCallback retry;
  const ErrV(this.m, this.retry, {super.key});
  @override
  Widget build(BuildContext c) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: const BoxDecoration(
              color: kRougeClair,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.wifi_off_rounded, size: 34, color: kRouge),
          ),
          const SizedBox(height: 14),
          Text(
            m,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14.5, height: 1.4),
          ),
          const SizedBox(height: 16),
          if (m.contains('reverser')) ...[
            FilledButton.icon(
              icon: const Icon(Icons.payments_outlined),
              label: const Text('Reverser l’argent maintenant'),
              onPressed: () async {
                await Navigator.push(
                  c,
                  MaterialPageRoute(builder: (_) => const ReversementsScreen()),
                );
                retry();
              },
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: retry, child: const Text('Réessayer')),
          ] else if (m.contains('abonnement')) ...[
            FilledButton.icon(
              icon: const Icon(Icons.workspace_premium),
              label: const Text('Payer mon abonnement'),
              onPressed: () async {
                await Navigator.push(
                  c,
                  MaterialPageRoute(builder: (_) => const AbonnementScreen()),
                );
                retry();
              },
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: retry, child: const Text('Réessayer')),
          ] else
            FilledButton(onPressed: retry, child: const Text('Réessayer')),
        ],
      ),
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
      if (s.connectionState != ConnectionState.done)
        return const Center(child: CircularProgressIndicator());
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
        leading: Icon(f == null ? Icons.upload_file : Icons.check_circle),
        title: Text(widget.label),
        subtitle: Text(f?.name ?? 'Appuyer pour choisir une image'),
        onTap: () async {
          final x = await ImagePicker().pickImage(
            source: ImageSource.gallery,
            imageQuality: 80,
            maxWidth: 1400,
          );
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
        ? const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        : s.hasError
        ? const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Document indisponible'),
          )
        : Image.memory(s.data!, height: 260, fit: BoxFit.contain),
  );
}

class Kpi extends StatelessWidget {
  final String l, v;
  final IconData i;

  /// Si fourni, la carte est cliquable (ouvre le détail correspondant).
  final VoidCallback? onTap;
  const Kpi(this.l, this.v, this.i, {super.key, this.onTap});
  @override
  Widget build(BuildContext c) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(
                      color: kVertClair,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(i, size: 20, color: kVert),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    v,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: kVertFonce,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    l,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: kGris,
                      height: 1.2,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          if (onTap != null)
            const Positioned(
              top: 6,
              right: 6,
              child: Icon(Icons.chevron_right, size: 18, color: kGris),
            ),
        ],
      ),
    ),
  );
}

typedef Tab3 = (String, IconData, Widget);

class TabScope extends InheritedWidget {
  final int index;
  final void Function(int) go;
  const TabScope({
    super.key,
    required this.index,
    required this.go,
    required super.child,
  });
  static TabScope? maybeOf(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<TabScope>();
  @override
  bool updateShouldNotify(TabScope o) => index != o.index;
}

/// Bouton retour pour les écrans des onglets (renvoie au 1er onglet).
Widget? backBtn(BuildContext c) {
  final t = TabScope.maybeOf(c);
  if (t != null && t.index != 0) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      tooltip: 'Retour',
      onPressed: () => t.go(0),
    );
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
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Color(0x122B2A28),
                blurRadius: 20,
                offset: Offset(0, -4),
              ),
            ],
          ),
          child: NavigationBar(
            selectedIndex: i,
            onDestinationSelected: (v) => setState(() => i = v),
            destinations: [
              for (final t in widget.tabs)
                NavigationDestination(icon: Icon(t.$2), label: t.$1),
            ],
          ),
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
    final rejete = p['statut'] == 'REJETE';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: rejete ? kRougeClair : kAccentClair,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            rejete ? Icons.block : Icons.hourglass_top_rounded,
            color: rejete ? kRouge : kAccentFonce,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              rejete
                  ? 'Compte rejeté : ${p['motif_rejet'] ?? ''}'
                  : 'Compte en attente de validation par l’administrateur. Toutes les fonctions seront disponibles après validation.',
              style: TextStyle(
                color: rejete ? kRouge : kAccentFonce,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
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
  Widget row(IconData i, String t, [String? s, Widget? trailing]) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Icon(i, size: 20),
    title: Text(t),
    subtitle: s == null || s.isEmpty ? null : Text(s),
    trailing: trailing,
  );
  // Pas de bouton « Appeler » vers son propre numéro.
  Widget tel(BuildContext x, String? t) =>
      (t == null || t.isEmpty || estMonNumero(x, t))
      ? const SizedBox.shrink()
      : IconButton(
          icon: const Icon(Icons.call),
          tooltip: 'Appeler',
          onPressed: () => appeler(x, t),
        );
  Widget ligne(String l, String v) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    title: Text(l),
    trailing: Text(v),
  );
  @override
  Widget build(BuildContext x) {
    final cl = M(c['client']),
        clu = M(cl['user']),
        pr = M(c['producteur']),
        pu = M(pr['user']);
    final pa = M(c['paiement']),
        lv = M(c['livraison']),
        lu = M(M(lv['livreur'])['user']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SChip('${c['statut']}', label: '${c['statut_libelle']}'),
            const Spacer(),
            Text(dt(c['created_at']), style: const TextStyle(fontSize: 12)),
          ],
        ),
        const SizedBox(height: 8),
        if (clu.isNotEmpty)
          row(
            Icons.person,
            'Client : ${nm(clu)}',
            '${clu['telephone'] ?? ''}',
            tel(x, clu['telephone']?.toString()),
          ),
        if (pr.isNotEmpty)
          row(
            Icons.agriculture,
            '${pr['nom_exploitation']}',
            '${pr['localisation'] ?? ''}${pr['ville'] != null ? ', ${pr['ville']}' : ''}${pr['province'] != null ? ' (${pr['province']})' : ''}${'${pu['telephone'] ?? ''}'.isNotEmpty ? '\nTél. ${pu['telephone']}' : ''}',
            tel(x, pu['telephone']?.toString()),
          ),
        row(
          Icons.location_on,
          'Adresse de livraison',
          '${c['adresse_livraison']}',
        ),
        row(Icons.schedule, 'Créneau : ${c['creneau_libelle'] ?? ''}'),
        if (c['type_livraison'] == 'VEHICULE')
          row(
            Icons.local_shipping,
            'Livraison en véhicule (commande en gros)',
            '${c['nb_tours'] ?? 1} tour(s) · ${fcfa(c['frais_livraison'])}',
          ),
        const Divider(),
        for (final l in L(c['lignes']))
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text('${l['quantite']} ${l['unite']} × ${l['nom_produit']}'),
            trailing: Text(fcfa(n(l['quantite']) * n(l['prix_unitaire']))),
          ),
        const Divider(),
        if (n(c['remise']) > 0)
          ligne(
            'Remise${c['code_promo'] != null ? ' (${c['code_promo']})' : ''}',
            '- ${fcfa(c['remise'])}',
          ),
        if (n(c['frais_livraison']) > 0)
          ligne('Frais de livraison', fcfa(c['frais_livraison'])),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Total',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          trailing: Text(
            fcfa(c['montant_total']),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ),
        if (pa.isNotEmpty)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.payments),
            title: Text('Paiement : ${modes[pa['mode']] ?? pa['mode']}'),
            trailing: SChip('${pa['statut']}'),
          ),
        if (lv.isNotEmpty)
          row(
            Icons.delivery_dining,
            'Livraison : ${lib[lv['statut']] ?? lv['statut']}',
            lu.isEmpty
                ? 'Aucun livreur assigné'
                : 'Livreur : ${nm(lu)} • ${lu['telephone'] ?? ''}${M(lv['livreur'])['vehicule'] != null ? ' • ${M(lv['livreur'])['vehicule']}' : ''}',
            tel(x, lu['telephone']?.toString()),
          ),
        if (c['motif_annulation'] != null)
          Text('Motif : ${c['motif_annulation']}'),
        if (L(c['historiques']).isNotEmpty) ...[
          const Divider(),
          const Text('Suivi', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          for (final (i, h) in L(c['historiques']).indexed)
            EtapeSuivi(
              titre: lib['${h['statut']}'] ?? '${h['statut']}',
              texte: '${dt(h['created_at'])}  ${h['commentaire'] ?? ''}',
              derniere: i == L(c['historiques']).length - 1,
            ),
        ],
      ],
    );
  }
}

/// Une étape du suivi : point orange relié aux suivantes par un trait, titre net et texte discret.
class EtapeSuivi extends StatelessWidget {
  final String titre, texte;
  final bool derniere;
  const EtapeSuivi({
    super.key,
    required this.titre,
    required this.texte,
    this.derniere = false,
  });
  @override
  Widget build(BuildContext c) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 26,
          child: Column(
            children: [
              Container(
                width: 16,
                height: 16,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: derniere ? kVert : Colors.white,
                  border: Border.all(color: kVert, width: 3),
                ),
              ),
              if (!derniere)
                Expanded(
                  child: Container(
                    width: 2,
                    color: kVert.withValues(alpha: .45),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titre,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  texte.trim(),
                  style: const TextStyle(color: kGris, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class CmdList extends StatefulWidget {
  final String path;
  final Map<String, String> filtres;
  final Widget Function(Map<String, dynamic>) detail;
  final String Function(Map<String, dynamic>) sub;

  /// Filtre sélectionné à l'ouverture ('' = toutes).
  final String initial;
  const CmdList(
    this.path,
    this.filtres,
    this.detail,
    this.sub, {
    super.key,
    this.initial = '',
  });
  @override
  State<CmdList> createState() => _CmdListState();
}

class _CmdListState extends State<CmdList> {
  late String s = widget.initial;
  @override
  Widget build(BuildContext c) => Column(
    children: [
      SizedBox(
        height: 52,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(8),
          children: [
            for (final e in widget.filtres.entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(e.value),
                  selected: s == e.key,
                  onSelected: (_) => setState(() => s = e.key),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: AsyncV<List<Map<String, dynamic>>>(
          key: ValueKey(s),
          loader: () async =>
              L((await Api.i.get(widget.path, {'statut': s}))['data']),
          builder: (ctx, l, re) => RefreshIndicator(
            onRefresh: re,
            child: l.isEmpty
                ? ListView(children: const [Empty('Aucune commande')])
                : ListView(
                    padding: const EdgeInsets.all(8),
                    children: [
                      for (final m in l)
                        Card(
                          child: ListTile(
                            title: Text('Commande du ${dt(m['created_at'])}'),
                            subtitle: Text(widget.sub(m)),
                            isThreeLine: true,
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SChip('${m['statut']}'),
                                Text(
                                  fcfa(m['montant_total']),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                            onTap: () async {
                              await Navigator.push(
                                ctx,
                                MaterialPageRoute(
                                  builder: (_) => widget.detail(m),
                                ),
                              );
                              re();
                            },
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    ],
  );
}

class CmdDetail extends StatefulWidget {
  final String path, title;
  final Map<String, dynamic> Function(Map<String, dynamic>)? pick;
  final List<Widget> Function(
    BuildContext,
    Map<String, dynamic>,
    Future<void> Function(),
  )
  actions;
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
    t = Timer.periodic(
      const Duration(seconds: 15),
      (_) => load(true),
    ); // suivi en temps réel
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> load([bool silent = false]) async {
    try {
      final r = await Api.i.get(widget.path);
      if (mounted)
        setState(() {
          d = M(r['data']);
          err = null;
        });
    } on ApiError catch (e) {
      if (mounted && !silent) setState(() => err = e.message);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: d == null
        ? (err != null
              ? ErrV(err!, () => load())
              : const Center(child: CircularProgressIndicator()))
        : RefreshIndicator(
            onRefresh: load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                CommandeCard(widget.pick?.call(d!) ?? d!),
                const SizedBox(height: 12),
                ...widget.actions(c, d!, load),
              ],
            ),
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
    'prenom': 'Prénom',
    'nom': 'Nom',
    'email': 'Email',
    'telephone': 'Téléphone',
    'ville': 'Ville ou province',
    'quartier': 'Quartier',
    'repere': 'Adresse détaillée / repère',
    'nom_exploitation': 'Nom de l’exploitation',
    'localisation': 'Localisation du dépôt',
    'description': 'Description',
    'vehicule': 'Mon véhicule (marque, modèle…)',
  };
  @override
  void initState() {
    super.initState();
    final u = M(context.read<Auth>().user);
    final p = M(u[u['role']]);
    final extra = switch (u['role']) {
      'client' => ['ville', 'quartier', 'repere'],
      'producteur' => [
        'nom_exploitation',
        'ville',
        'localisation',
        'description',
      ],
      'livreur' => ['vehicule'],
      _ => <String>[],
    };
    k = {
      for (final e in ['prenom', 'nom', 'email', 'telephone'])
        e: TextEditingController(text: '${u[e] ?? ''}'),
      for (final e in extra) e: TextEditingController(text: '${p[e] ?? ''}'),
    };
  }

  Future<void> pw() async {
    final t = ctl(['a', 'b', 'c']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => AlertDialog(
        title: const Text('Changer le mot de passe'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: t['a'],
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Mot de passe actuel',
              ),
            ),
            TextField(
              controller: t['b'],
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Nouveau (8 car. min)',
              ),
            ),
            TextField(
              controller: t['c'],
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Confirmer'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(x, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(x, true),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await run(
      context,
      () => Api.i.put('/me/password', {
        'current_password': t['a']!.text,
        'password': t['b']!.text,
        'password_confirmation': t['c']!.text,
      }),
      ok: 'Mot de passe modifié',
    );
  }

  @override
  Widget build(BuildContext c) {
    final a = c.watch<Auth>();
    final u = M(a.user);
    final lv = M(u['livreur']);
    return Scaffold(
      appBar: AppBar(leading: backBtn(c), title: const Text('Mon compte')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(child: Chip(label: Text('${u['role']}'.toUpperCase()))),
          const StatutBanner(),
          if (u['role'] == 'livreur') ...[
            SwitchListTile(
              title: const Text('Je suis disponible'),
              value: lv['disponible'] == true,
              onChanged: (v) => run(c, () => a.update({'disponible': v})),
            ),
            SwitchListTile(
              title: const Text('Équipé pour le froid'),
              subtitle: const Text(
                'Véhicule réfrigéré ou glacière : vous pouvez livrer les produits périssables.',
              ),
              value: lv['refrigere'] == true,
              onChanged: (v) => run(c, () => a.update({'refrigere': v})),
            ),
            _ZoneLivreur(
              valeur: lv['id_zone'],
              onChanged: (v) => run(
                c,
                () => a.update({'id_zone': v}),
                ok: 'Zone enregistrée',
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: DropdownButtonFormField<String>(
                initialValue: typesVehicule.containsKey(lv['type_vehicule'])
                    ? '${lv['type_vehicule']}'
                    : 'MOTO',
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Type de véhicule',
                  helperText:
                      'Les commandes en gros (sacs…) vont aux livreurs qui ont un véhicule.',
                ),
                items: [
                  for (final e in typesVehicule.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => run(
                  c,
                  () => a.update({'type_vehicule': v}),
                  ok: 'Véhicule enregistré',
                ),
              ),
            ),
          ],
          if (u['role'] == 'producteur' || u['role'] == 'livreur') ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: DropdownButtonFormField<String>(
                initialValue: provinces.contains(M(u[u['role']])['province'])
                    ? '${M(u[u['role']])['province']}'
                    : null,
                decoration: InputDecoration(
                  labelText: 'Ma province',
                  helperText: u['role'] == 'livreur'
                      ? 'Vous livrez uniquement les producteurs de votre province.'
                      : 'Vos commandes sont livrées par les livreurs de votre province.',
                ),
                items: [
                  for (final p in provinces)
                    DropdownMenuItem(value: p, child: Text(p)),
                ],
                onChanged: (v) => run(
                  c,
                  () => a.update({'province': v}),
                  ok: 'Province enregistrée',
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.workspace_premium, color: kVert),
                title: const Text('Mon abonnement'),
                subtitle: Text(
                  M(u['abonnement'])['a_jour'] == true
                      ? 'À jour jusqu’au ${jour(M(u['abonnement'])['date_fin'])}'
                      : 'Pas à jour : payez pour accéder à la plateforme',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  c,
                  MaterialPageRoute(builder: (_) => const AbonnementScreen()),
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance_wallet, color: kVert),
                title: const Text('Mon portefeuille'),
                subtitle: const Text('Mon argent, retirer quand je veux'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  c,
                  MaterialPageRoute(builder: (_) => const PortefeuilleScreen()),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          for (final e in k.entries)
            tf(
              e.value,
              labels[e.key] ?? e.key,
              lines: e.key == 'repere' || e.key == 'description' ? 2 : 1,
            ),
          FilledButton.icon(
            icon: const Icon(Icons.save),
            label: const Text('Enregistrer'),
            onPressed: () => run(
              c,
              () => a.update({
                for (final e in k.entries) e.key: e.value.text.trim(),
              }),
              ok: 'Profil mis à jour',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.lock),
            label: const Text('Changer le mot de passe'),
            onPressed: pw,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.logout),
            label: const Text('Se déconnecter'),
            onPressed: () async {
              final favs = c.read<Favs>();
              await a.logout();
              // Retour direct à l'accueil, quel que soit l'écran ouvert
              navKey.currentState?.popUntil((r) => r.isFirst);
              favs.load();
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.notifications),
            title: const Text('Mes notifications'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              c,
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            ),
          ),
          if (u['role'] != 'admin') ...[
            const Divider(height: 32),
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: kRouge,
                backgroundColor: kRougeClair,
              ),
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Supprimer mon compte'),
              onPressed: () async {
                await supprimerCompte(c);
                if (c.mounted) c.read<Favs>().load();
              },
            ),
          ],
        ],
      ),
    );
  }
}

// ---------- Notifications (alerte sonore + liste) ----------
void ouvrirNotifications() => navKey.currentState?.push(
  MaterialPageRoute(builder: (_) => const NotificationsScreen()),
);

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
        NotifSysteme.demanderAutorisation(); // une fois connecté
        unawaited(
          NotificationsScreen.precharger().catchError(
            (_) => <Map<String, dynamic>>[],
          ),
        );
        return;
      }
      if (id > dernier) {
        dernier = id;
        unawaited(
          NotificationsScreen.precharger().catchError(
            (_) => <Map<String, dynamic>>[],
          ),
        );
        NotifSysteme.afficher(id, '${d['titre']}', '${d['message']}');
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.heavyImpact();
        msgKey.currentState?.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 8),
            content: Text(
              '${d['titre']} : ${d['message']}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            action: SnackBarAction(
              label: 'Voir',
              onPressed: () => navKey.currentState?.push(
                MaterialPageRoute(builder: (_) => const NotificationsScreen()),
              ),
            ),
          ),
        );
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
      final s = (await SharedPreferences.getInstance()).getString(
        'favoris_locaux',
      );
      locaux = s == null ? [] : L(jsonDecode(s));
      ids = {for (final p in locaux) n(p['id']).toInt()};
    }
    notifyListeners();
  }

  Future<void> _saveLocal() async {
    (await SharedPreferences.getInstance()).setString(
      'favoris_locaux',
      jsonEncode(locaux),
    );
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

/// Liste des notifications : la dernière version connue s'affiche tout de suite, puis se met à jour.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  static String get _cle =>
      CacheApi.cle('/notifications', {'u': Api.i.token?.hashCode});

  /// Charge la liste en avance (appelé quand une notification arrive) pour une ouverture immédiate.
  static Future<List<Map<String, dynamic>>> precharger() async {
    final l = L((await Api.i.get('/notifications'))['data']);
    CacheApi.ecrire(_cle, {'data': l}, disque: false);
    return l;
  }

  @override
  State<NotificationsScreen> createState() => _NotifsState();
}

class _NotifsState extends State<NotificationsScreen> {
  List<Map<String, dynamic>>? l;
  String? err;

  @override
  void initState() {
    super.initState();
    final m = CacheApi.immediat(NotificationsScreen._cle);
    if (m != null) l = L(m['data']);
    load();
  }

  Future<void> load() async {
    if (Api.i.token == null) {
      // Visiteur : pas encore de notification
      setState(() => l = []);
      return;
    }
    try {
      final r = await NotificationsScreen.precharger();
      if (mounted)
        setState(() {
          l = r;
          err = null;
        });
      unawaited(Api.i.post('/notifications/lire').catchError((_) => null));
    } on ApiError catch (e) {
      if (mounted && l == null) setState(() => err = e.message);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: const Text('Notifications')),
    body: l == null
        ? (err != null
              ? ErrV(err!, load)
              : const Center(child: CircularProgressIndicator()))
        : RefreshIndicator(
            onRefresh: load,
            child: l!.isEmpty
                ? ListView(children: const [Empty('Aucune notification')])
                : ListView(
                    children: [
                      for (final m in l!)
                        ListTile(
                          leading: Icon(
                            m['lu'] == true
                                ? Icons.notifications_none
                                : Icons.notifications_active,
                          ),
                          title: Text('${m['titre']}'),
                          subtitle: Text(
                            '${m['message']}\n${dt(m['created_at'])}',
                          ),
                          isThreeLine: true,
                        ),
                    ],
                  ),
          ),
  );
}

/// Zone habituelle du livreur : les commandes de cette zone lui sont attribuées en priorité.
class _ZoneLivreur extends StatefulWidget {
  final dynamic valeur;
  final ValueChanged<int?> onChanged;
  const _ZoneLivreur({required this.valeur, required this.onChanged});
  @override
  State<_ZoneLivreur> createState() => _ZoneLivreurState();
}

class _ZoneLivreurState extends State<_ZoneLivreur> {
  List<Map<String, dynamic>> zones = [];

  @override
  void initState() {
    super.initState();
    Api.i
        .get('/zones')
        .then((r) {
          if (mounted) setState(() => zones = L(r['data']));
        })
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext c) {
    final v = widget.valeur == null ? null : n(widget.valeur).toInt();
    final connue = zones.any((z) => n(z['id']).toInt() == v);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: DropdownButtonFormField<int>(
        key: ValueKey('zone-${zones.length}-$v'),
        initialValue: connue ? v : null,
        decoration: const InputDecoration(
          labelText: 'Ma zone habituelle',
          helperText:
              'Les commandes de votre zone vous sont attribuées en priorité.',
        ),
        items: [
          for (final z in zones)
            DropdownMenuItem(
              value: n(z['id']).toInt(),
              child: Text('${z['nom']}'),
            ),
        ],
        onChanged: widget.onChanged,
      ),
    );
  }
}
