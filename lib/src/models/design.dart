import 'dart:io';

/// Room types the user can tag their photo with.
enum RoomType {
  livingRoom('Living room'),
  bedroom('Bedroom'),
  kitchen('Kitchen'),
  bathroom('Bathroom'),
  homeOffice('Home office'),
  diningRoom('Dining room'),
  kidsRoom('Kids room'),
  outdoor('Outdoor / patio');

  const RoomType(this.label);
  final String label;
}

/// Curated design styles. Kept small and opinionated for v1.
enum DesignStyle {
  modern('Modern', 'Clean lines, neutral palette, uncluttered'),
  scandinavian('Scandinavian', 'Light woods, cozy textiles, airy'),
  japandi('Japandi', 'Japanese minimalism meets Nordic warmth'),
  midCentury('Mid-century', 'Walnut, organic curves, retro accents'),
  bohemian('Bohemian', 'Layered textures, plants, earthy colors'),
  industrial('Industrial', 'Exposed materials, metal, moody tones'),
  coastal('Coastal', 'Breezy whites, blues, natural fibers'),
  farmhouse('Farmhouse', 'Rustic warmth, shiplap, vintage touches');

  const DesignStyle(this.label, this.blurb);
  final String label;
  final String blurb;
}

/// How strongly the generation must preserve the existing room.
/// This is the direct answer to the #1 competitor complaint
/// ("it generated a completely different room").
enum LayoutFidelity {
  restyle(
    'Restyle only',
    'Keep my furniture and layout. Change colors, materials and decor.',
  ),
  redesign(
    'Redesign',
    'Keep walls, windows and camera angle. Replace furniture freely.',
  ),
  reimagine(
    'Reimagine',
    'Creative freedom. Room structure stays, everything else can change.',
  );

  const LayoutFidelity(this.label, this.blurb);
  final String label;
  final String blurb;
}

/// Parameters sent to the generation backend.
class DesignRequest {
  const DesignRequest({
    required this.photo,
    required this.roomType,
    required this.style,
    required this.fidelity,
    this.customPrompt,
    this.retryOf,
    this.refinement,
  });

  final File photo;
  final RoomType roomType;
  final DesignStyle style;
  final LayoutFidelity fidelity;
  final String? customPrompt;

  /// Design id being retried. The first retry per design is free:
  /// a bad result should never cost the user a credit.
  final String? retryOf;

  /// What the user wants changed vs. the previous attempt
  /// ("brighter, keep my sofa"). Emphasized in the retry prompt.
  final String? refinement;

  DesignRequest asRetryOf(String designId, {String? refinement}) =>
      DesignRequest(
        photo: photo,
        roomType: roomType,
        style: style,
        fidelity: fidelity,
        customPrompt: customPrompt,
        retryOf: designId,
        refinement: refinement,
      );
}

/// A named color in the design's palette.
class PaletteColor {
  const PaletteColor({required this.name, required this.hex});
  final String name;
  final String hex;

  /// Parses "#RRGGBB"; falls back to a neutral on bad data.
  int get argb {
    final cleaned = hex.replaceAll('#', '');
    return 0xFF000000 | (int.tryParse(cleaned, radix: 16) ?? 0x999999);
  }
}

/// Actionable notes extracted from a generated design:
/// the "shopping list" layer on top of the picture.
class DesignNotes {
  const DesignNotes({
    required this.palette,
    required this.pieces,
    this.tip,
  });

  final List<PaletteColor> palette;
  final List<String> pieces;
  final String? tip;

  static DesignNotes? fromMap(Map<String, dynamic>? map) {
    if (map == null) return null;
    final palette = (map['palette'] as List? ?? [])
        .whereType<Map>()
        .map((c) => PaletteColor(
              name: c['name']?.toString() ?? '',
              hex: c['hex']?.toString() ?? '#999999',
            ))
        .where((c) => c.name.isNotEmpty)
        .toList();
    final pieces =
        (map['pieces'] as List? ?? []).map((p) => p.toString()).toList();
    if (palette.isEmpty && pieces.isEmpty) return null;
    return DesignNotes(
      palette: palette,
      pieces: pieces,
      tip: map['tip']?.toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'palette': [
          for (final c in palette) {'name': c.name, 'hex': c.hex},
        ],
        'pieces': pieces,
        if (tip != null) 'tip': tip,
      };
}

/// A completed generation.
class Design {
  const Design({
    required this.id,
    required this.beforeUrl,
    required this.afterUrl,
    required this.roomType,
    required this.style,
    required this.createdAt,
    this.notes,
  });

  final String id;

  /// Local file path (demo mode) or download URL (live mode).
  final String beforeUrl;
  final String afterUrl;
  final RoomType roomType;
  final DesignStyle style;
  final DateTime createdAt;
  final DesignNotes? notes;

  factory Design.fromMap(String id, Map<String, dynamic> map) {
    return Design(
      id: id,
      beforeUrl: map['beforeUrl'] as String? ?? '',
      afterUrl: map['afterUrl'] as String? ?? '',
      roomType: RoomType.values.asNameMap()[map['roomType']] ??
          RoomType.livingRoom,
      style:
          DesignStyle.values.asNameMap()[map['style']] ?? DesignStyle.modern,
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '') ??
              DateTime.now(),
      notes: DesignNotes.fromMap(
        (map['notes'] as Map?)?.cast<String, dynamic>(),
      ),
    );
  }

  Map<String, dynamic> toMap() => {
        'beforeUrl': beforeUrl,
        'afterUrl': afterUrl,
        'roomType': roomType.name,
        'style': style.name,
        'createdAt': createdAt.toIso8601String(),
        if (notes != null) 'notes': notes!.toMap(),
      };
}
