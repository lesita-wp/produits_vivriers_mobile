import 'package:flutter/foundation.dart';
import 'package:google_mlkit_subject_segmentation/google_mlkit_subject_segmentation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

// ---------- Détourage automatique des photos de produits ----------
// Quand un producteur envoie la photo d'un produit, le téléphone enlève le fond
// (ML Kit de Google, directement sur l'appareil : gratuit, sans serveur ni clé).
// Le résultat est un PNG transparent, recadré autour du produit, envoyé avec la photo :
// le serveur le range dans produits/detoures/ et l'app fait « flotter » le produit,
// comme les autres. Si le détourage échoue (web, ancien téléphone, photo sans vrai
// fond comme un tas de tomates…), on n'envoie rien : le produit s'affiche dans un rond.

/// Renvoie la version détourée de [photo], ou null si ce n'est pas possible.
Future<XFile?> detourerPhoto(XFile photo) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  final segmenteur = SubjectSegmenter(
    options: SubjectSegmenterOptions(
      enableForegroundBitmap: true,
      enableForegroundConfidenceMask: false,
      enableMultipleSubjects: SubjectResultOptions(enableConfidenceMask: false, enableSubjectBitmap: false),
    ),
  );
  try {
    final r = await segmenteur.processImage(InputImage.fromFilePath(photo.path)).timeout(const Duration(seconds: 40));
    final png = r.foregroundBitmap;
    if (png == null) return null;
    final net = await compute(_recadrer, png);
    if (net == null) return null;
    return XFile.fromData(net, name: 'detouree.png', mimeType: 'image/png');
  } catch (_) {
    return null; // modèle pas encore téléchargé, pas de sujet trouvé… : on garde la photo seule
  } finally {
    segmenteur.close();
  }
}

/// Recadre autour du produit (pixels non transparents), réduit à 700 px maximum.
/// Renvoie null si le résultat n'est pas un vrai détourage.
Uint8List? _recadrer(Uint8List png) {
  final im = img.decodePng(png);
  if (im == null) return null;
  final w = im.width, h = im.height;
  var x0 = w, y0 = h, x1 = -1, y1 = -1, opaques = 0;
  for (final p in im) {
    if (p.a > 40) {
      opaques++;
      if (p.x < x0) x0 = p.x;
      if (p.x > x1) x1 = p.x;
      if (p.y < y0) y0 = p.y;
      if (p.y > y1) y1 = p.y;
    }
  }
  final part = opaques / (w * h);
  // Presque rien gardé (aucun produit reconnu) ou presque tout (la photo n'a pas de fond) : on abandonne.
  if (x1 < 0 || part < .02 || part > .92) return null;
  final marge = ((x1 - x0 + y1 - y0) * .03).round();
  x0 = (x0 - marge).clamp(0, w - 1);
  y0 = (y0 - marge).clamp(0, h - 1);
  x1 = (x1 + marge).clamp(0, w - 1);
  y1 = (y1 + marge).clamp(0, h - 1);
  var out = img.copyCrop(im, x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1);
  final cote = out.width > out.height ? out.width : out.height;
  if (cote > 700) {
    out = out.width >= out.height
        ? img.copyResize(out, width: 700, interpolation: img.Interpolation.average)
        : img.copyResize(out, height: 700, interpolation: img.Interpolation.average);
  }
  return img.encodePng(out, level: 6);
}
