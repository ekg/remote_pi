// Material 3 redesign — screenshot harness.
//
// Renders the redesigned surfaces at a phone-sized canvas and writes PNGs to
// `test/screenshots/goldens/`. Run with:
//
// ```bash
// flutter test test/screenshots/redesign_screens_test.dart --update-goldens
// ```
//
// These are the deliverable screenshots for the fork: they show the light and
// dark M3 palettes, a wallpaper-derived palette, the assistant prose at the
// selected type settings, and the new Typography settings section. Using
// goldens (rather than a device) keeps them reproducible in CI on any machine.

import 'package:app/data/preferences/preferences.dart';
import 'package:app/domain/session_state.dart';
import 'package:app/ui/chat/widgets/message_bubble.dart';
import 'package:app/ui/core/themes/themes.dart';
import 'package:app/ui/settings/widgets/typography_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'font_loader.dart';

/// In-memory secure storage so [Preferences] works without platform channels.
class _FakeStorage implements FlutterSecureStorage {
  final Map<String, String> _s = {};
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _s[key];
  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _s.remove(key);
    } else {
      _s[key] = value;
    }
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadScreenshotFonts);

  // Phone-sized canvas (1080x2340 @ 3x = a 360x780dp viewport) for every
  // screenshot; `tearDown` restores the default 800x600 so other suites are
  // unaffected.
  setUp(() {
    binding.window.physicalSizeTestValue = const Size(1080, 2340);
    binding.window.devicePixelRatioTestValue = 3.0;
  });
  tearDown(() {
    binding.window.clearPhysicalSizeTestValue();
    binding.window.clearDevicePixelRatioTestValue();
  });

  // The app's real default is the platform UI font (Roboto on Android); the
  // test engine's "platform font" is the Ahem placeholder, so the harness pins
  // Roboto to reproduce what a phone actually shows.
  const androidDefault = AppUiStyle(sansFont: AppSansFont.roboto);

  Widget harness({
    required Widget child,
    required ThemeData theme,
    AppUiStyle style = androidDefault,
  }) {
    return ChangeNotifierProvider<Preferences>.value(
      value: Preferences(_FakeStorage()),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget conversation() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      UserBubble(
        const UserMsg(
          id: 'u1',
          text: 'Why is my relay dropping the connection?',
          status: UserMsgStatus.confirmed,
        ),
      ),
      const SizedBox(height: 20),
      AssistantBubble(
        const AssistantMsg(
          id: 'a1',
          text:
              'Two things can strand a connection:\n\n'
              '1. **A stalled WebSocket handshake.** If the relay accepts the '
              'TCP connection and never completes the upgrade, `connect()` '
              'never settles and every later command queues behind it.\n'
              '2. **A failed first connect.** The retry loop only engages '
              'after one successful connect.\n\n'
              'Both are fixed now:\n\n'
              '```dart\n'
              'const HANDSHAKE_TIMEOUT_MS = 10_000;\n'
              '```\n',
        ),
      ),
    ],
  );

  testWidgets('chat — light M3', (tester) async {
    await tester.pumpWidget(
      harness(
        theme: buildLightTheme(style: androidDefault),
        child: SingleChildScrollView(child: conversation()),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/chat_light.png'),
    );
  });

  testWidgets('chat — dark M3', (tester) async {
    await tester.pumpWidget(
      harness(
        theme: buildDarkTheme(style: androidDefault),
        child: SingleChildScrollView(child: conversation()),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/chat_dark.png'),
    );
  });

  testWidgets('chat — wallpaper-derived palette (Monet)', (tester) async {
    await tester.pumpWidget(
      harness(
        // A wallpaper-ish green: what Android 12+ hands us on a Monet device.
        theme: buildDarkTheme(
          dynamicSeed: const Color(0xFF3A6B35),
          style: androidDefault,
        ),
        child: SingleChildScrollView(child: conversation()),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/chat_dynamic_seed.png'),
    );
  });

  testWidgets('chat — readable type settings (Manrope, loose leading)',
      (tester) async {
    const style = AppUiStyle(
      sansFont: AppSansFont.manrope,
      monoFont: AppMonoFont.jetBrainsMono,
      lineHeight: AppLineHeight.loose,
    );
    await tester.pumpWidget(
      harness(
        theme: buildLightTheme(style: style),
        style: style,
        child: SingleChildScrollView(child: conversation()),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/chat_readable_typography.png'),
    );
  });

  testWidgets('settings — Typography section', (tester) async {
    await tester.pumpWidget(
      harness(
        theme: buildLightTheme(style: androidDefault),
        child: const SingleChildScrollView(child: TypographySection()),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/settings_typography.png'),
    );
  });
}
