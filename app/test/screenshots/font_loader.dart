// Real fonts for the screenshot goldens.
//
// `flutter test` ships only the Ahem placeholder face, so text renders as
// black boxes unless a real font is loaded. These helpers load TTFs/OTFs from
// the running Flutter SDK and the distro into the test font collections under
// the family names the app actually asks for (`Roboto`, the app's default mono
// `Courier`, `MaterialIcons` for the icon glyphs), plus the alternative
// families the Typography settings offer.
//
// Everything is best-effort: a missing file is skipped, and the golden simply
// falls back to the placeholder. That keeps the screenshots reproducible on
// any machine without pinning font paths in the repo.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads every screenshot font once. Call from `setUpAll`.
Future<void> loadScreenshotFonts() async {
  final sdk = _flutterRoot();
  final materialFonts = sdk == null
      ? null
      : Directory('$sdk/bin/cache/artifacts/material_fonts');

  Future<void> load(String family, List<String> paths) async {
    final loader = FontLoader(family);
    var any = false;
    for (final p in paths) {
      final f = File(p);
      if (!f.existsSync()) continue;
      loader.addFont(f.readAsBytes().then((b) => ByteData.sublistView(b)));
      any = true;
    }
    if (any) await loader.load();
  }

  final roboto = <String>[
    if (materialFonts != null) '${materialFonts.path}/Roboto-Regular.ttf',
    if (materialFonts != null) '${materialFonts.path}/Roboto-Bold.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
  ];

  // Body fonts.
  await load('Roboto', roboto);
  await load('Inter', roboto);
  await load('Manrope', [
    '/usr/share/fonts/truetype/lato/Lato-Medium.ttf',
    ...roboto,
  ]);
  await load('Noto Sans', roboto);

  // Code fonts. The app's default mono family is `Courier`, so the screenshots
  // need *some* fixed-width face registered under that name.
  const mono = [
    '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf',
    '/usr/share/texmf/fonts/opentype/public/lm/lmmono10-regular.otf',
  ];
  await load('Courier', mono);
  await load('monospace', mono);
  await load('JetBrains Mono', mono);
  await load('Iosevka', mono);
  await load('Source Code Pro', mono);

  // Icons (the copy button on code blocks, chevrons, …).
  if (materialFonts != null) {
    await load('MaterialIcons', [
      '${materialFonts.path}/MaterialIcons-Regular.otf',
    ]);
  }
  // The app's icon set ships its own face in the pub cache; without it every
  // glyph renders as a box.
  // Fonts declared by a package resolve as `packages/<pkg>/<family>`, which is
  // what `IconData.fontPackage` produces at runtime. The icon set ships one
  // face per weight (Lucide100…Lucide600).
  for (final entry in {
    'Lucide': 'assets/lucide.ttf',
    'Lucide400': 'assets/build_font/LucideVariable-w400.ttf',
    'Lucide500': 'assets/build_font/LucideVariable-w500.ttf',
    'Lucide600': 'assets/build_font/LucideVariable-w600.ttf',
  }.entries) {
    final f = _pubCacheAsset('lucide_icons_flutter', entry.value);
    if (f != null) {
      await load('packages/lucide_icons_flutter/${entry.key}', [f]);
    }
  }
}

/// Newest `<package>-<version>/<relative>` under the pub cache, if present.
String? _pubCacheAsset(String package, String relative) {
  final cache = Directory('${Platform.environment['HOME'] ?? ''}/.pub-cache/hosted/pub.dev');
  if (!cache.existsSync()) return null;
  final dirs =
      cache
          .listSync()
          .whereType<Directory>()
          .map((d) => d.path)
          .where((p) => p.split('/').last.startsWith('$package-'))
          .toList()
        ..sort();
  for (final d in dirs.reversed) {
    final f = File('$d/$relative');
    if (f.existsSync()) return f.path;
  }
  return null;
}

String? _flutterRoot() {
  // `Platform.resolvedExecutable` is <flutter>/bin/cache/dart-sdk/bin/dart.
  final exe = File(Platform.resolvedExecutable);
  var dir = exe.parent; // bin
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
        .existsSync()) {
      return dir.path;
    }
    if (File('${dir.path}/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
        .existsSync()) {
      return '${dir.path}/..';
    }
    dir = dir.parent;
  }
  final env = Platform.environment['FLUTTER_ROOT'];
  if (env != null && env.isNotEmpty) return env;
  return null;
}
