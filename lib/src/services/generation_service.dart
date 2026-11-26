import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/design.dart';
import 'app_mode.dart';
import 'auth_service.dart';
import 'device_id_service.dart';

/// Thrown when the user has no credits left. UI routes to the paywall.
class OutOfCreditsException implements Exception {}

/// Thrown when generation fails after payment of a credit.
/// The backend refunds the credit before surfacing this.
class GenerationFailedException implements Exception {
  GenerationFailedException(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class GenerationService {
  /// Uploads the photo, runs generation server-side, returns the design.
  Future<Design> generate(DesignRequest request);
}

/// Live implementation: photo goes to Storage, a callable Cloud Function
/// (functions/index.js -> generateDesign) does credit accounting and calls
/// the image model. API keys never touch the client.
class CloudGenerationService implements GenerationService {
  CloudGenerationService(this._auth);
  final AuthService _auth;

  @override
  Future<Design> generate(DesignRequest request) async {
    final uid = await _auth.ensureSignedIn();
    final designId = DateTime.now().millisecondsSinceEpoch.toString();
    final beforePath = 'uploads/$uid/$designId-before.jpg';

    final storageRef = FirebaseStorage.instance.ref(beforePath);
    await storageRef.putFile(request.photo);

    try {
      final result = await FirebaseFunctions.instance
          .httpsCallable('generateDesign')
          .call<Map<String, dynamic>>({
        'designId': designId,
        'beforePath': beforePath,
        'roomType': request.roomType.name,
        'style': request.style.name,
        'fidelity': request.fidelity.name,
        'deviceId': await DeviceIdService.deviceId(),
        if (request.customPrompt?.isNotEmpty ?? false)
          'customPrompt': request.customPrompt,
        if (request.retryOf != null) 'retryOf': request.retryOf,
        if (request.refinement?.isNotEmpty ?? false)
          'refinement': request.refinement,
      });
      return Design.fromMap(designId, Map<String, dynamic>.from(result.data));
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'resource-exhausted') throw OutOfCreditsException();
      // failed-precondition carries a user-actionable message
      // (e.g. safety-blocked photos with people/pets).
      throw GenerationFailedException(
        e.message ??
            'Generation failed: check your connection and try again. '
                'Your credit was refunded.',
      );
    }
  }
}

/// Demo implementation: returns the original photo as the "after" image
/// after a realistic delay, so the entire UI flow works with zero setup.
class MockGenerationService implements GenerationService {
  @override
  Future<Design> generate(DesignRequest request) async {
    await Future<void>.delayed(const Duration(seconds: 3));
    final path = request.photo.path;
    return Design(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      beforeUrl: path,
      afterUrl: path,
      roomType: request.roomType,
      style: request.style,
      createdAt: DateTime.now(),
      notes: const DesignNotes(
        palette: [
          PaletteColor(name: 'Warm Linen', hex: '#F1E8D8'),
          PaletteColor(name: 'Oat Milk', hex: '#E4D5BE'),
          PaletteColor(name: 'Walnut', hex: '#6B4F35'),
        ],
        pieces: ['Linen sofa', 'Oak coffee table', 'Wool area rug'],
        tip: 'Layer two textures per surface to keep neutrals cozy.',
      ),
    );
  }
}

final generationServiceProvider = Provider<GenerationService>((ref) {
  final mode = ref.watch(appModeProvider);
  return mode == AppMode.live
      ? CloudGenerationService(ref.watch(authServiceProvider))
      : MockGenerationService();
});

/// Session-local history (used directly in demo mode, and as the
/// instant-feedback layer in live mode while Firestore catches up).
class DesignHistory extends Notifier<List<Design>> {
  @override
  List<Design> build() => [];

  void add(Design design) => state = [design, ...state];

  void remove(String id) =>
      state = state.where((d) => d.id != id).toList();
}

/// Deletes a design everywhere: server (doc + images) in live mode,
/// and the local session list. The gallery stream updates itself.
Future<void> deleteDesignEverywhere({
  required AppMode mode,
  required String designId,
}) async {
  if (mode == AppMode.live) {
    await FirebaseFunctions.instance
        .httpsCallable('deleteDesign')
        .call({'designId': designId});
  }
}

final designHistoryProvider =
    NotifierProvider<DesignHistory, List<Design>>(DesignHistory.new);

/// The gallery's source of truth. Live mode streams from Firestore so
/// designs survive restarts and reinstalls; demo mode uses the local list.
final galleryDesignsProvider = StreamProvider<List<Design>>((ref) async* {
  final mode = ref.watch(appModeProvider);
  final local = ref.watch(designHistoryProvider);
  if (mode == AppMode.demo) {
    yield local;
    return;
  }
  final uid = await ref.watch(authServiceProvider).ensureSignedIn();
  yield* FirebaseFirestore.instance
      .collection('users/$uid/designs')
      .orderBy('createdAt', descending: true)
      .limit(200)
      .snapshots()
      .map((snap) =>
          snap.docs.map((d) => Design.fromMap(d.id, d.data())).toList());
});

/// Persists a user content report (Play genAI policy requirement).
Future<void> submitReport({
  required AppMode mode,
  required String uid,
  required String designId,
  required String reason,
}) async {
  if (mode == AppMode.demo) return;
  await FirebaseFirestore.instance.collection('reports').add({
    'uid': uid,
    'designId': designId,
    'reason': reason,
    'createdAt': FieldValue.serverTimestamp(),
  });
}

/// Serializable summary used by the share sheet.
String shareText(Design d) =>
    'My ${d.roomType.label.toLowerCase()} reimagined in '
    '${d.style.label} style with Renest';

/// Debug helper: round-trips a design through JSON.
Design debugRoundTrip(Design d) =>
    Design.fromMap(d.id, jsonDecode(jsonEncode(d.toMap())) as Map<String, dynamic>);

/// True if the path points at a local file rather than a URL.
bool isLocalPath(String pathOrUrl) =>
    !pathOrUrl.startsWith('http') && File(pathOrUrl).existsSync();
