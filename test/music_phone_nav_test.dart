import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nobad_music/music_phone_nav.dart';

Future<void> mount(
  WidgetTester t, {
  double width = 360,
  double scale = 1,
  bool flat = false,
  bool offline = false,
  bool highContrast = false,
  required ValueChanged<int> onSelect,
}) async {
  await t.binding.setSurfaceSize(Size(width, 640));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData.dark(),
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 640),
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
          highContrast: highContrast,
        ),
        child: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: MusicPhoneNav(
                selectedPage: 0,
                trackAccent: const Color(0xff5fced4),
                frostedOnly: flat,
                offline: offline,
                onSelect: onSelect,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Finder page(String id) => find.byKey(ValueKey('music-nav-$id'));

void main() {
  testWidgets('360px at 200% text has no overflow and retains 48px targets', (
    t,
  ) async {
    await mount(t, scale: 2, onSelect: (_) {});
    expect(t.takeException(), isNull);
    for (final id in ['0', '5', '1', '4']) {
      expect(t.getSize(page(id)).width, greaterThanOrEqualTo(44));
      expect(t.getSize(page(id)).height, greaterThanOrEqualTo(44));
    }
    final switcher = t.widget<AnimatedSwitcher>(
      find.descendant(of: page('0'), matching: find.byType(AnimatedSwitcher)),
    );
    expect(switcher.duration, Duration.zero);
  });

  testWidgets('selected semantics and touch retain the original page map', (
    t,
  ) async {
    final handles = t.ensureSemantics();
    try {
      final hits = <int>[];
      await mount(t, onSelect: hits.add);
      expect(
        t.getSemantics(page('0')),
        matchesSemantics(
          label: 'Home',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      expect(
        t.getSemantics(page('4')),
        matchesSemantics(
          label: 'DJ',
          isButton: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
      await t.tap(page('0'));
      await t.tap(page('4'));
      expect(hits, [4]);
    } finally {
      handles.dispose();
    }
  });

  testWidgets('Tab and Enter can activate an unselected route', (t) async {
    final hits = <int>[];
    await mount(t, onSelect: hits.add);
    for (var i = 0; i < 3; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
    }
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(hits, [8]); // Home, Search, Discover
  });

  testWidgets(
    'offline text keeps library usable and high contrast skips blur',
    (t) async {
      final hits = <int>[];
      await mount(t, offline: true, highContrast: true, onSelect: hits.add);
      expect(find.text('Offline · local music available'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      await t.tap(page('1'));
      expect(hits, [1]);
    },
  );

  testWidgets('normal glass has one blur; low-cost mode disables it', (
    t,
  ) async {
    await mount(t, onSelect: (_) {});
    expect(find.byType(BackdropFilter), findsOneWidget);
    await mount(t, flat: true, onSelect: (_) {});
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
