import 'package:app/design_system/design_system.dart';
import 'package:app/features/gallery/gallery_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'pump.dart';

void main() {
  PlayerPitchCard card({
    PitchCardRole role = PitchCardRole.none,
    PitchCardState state = PitchCardState.normal,
    int? minute,
    VoidCallback? onTap,
  }) => PlayerPitchCard(
    name: 'Mensah',
    value: '7.2',
    detail: 'ZAM (A)',
    primary: Colors.red,
    secondary: Colors.white,
    role: role,
    state: state,
    minute: minute,
    onTap: onTap,
  );

  group('PlayerPitchCard', () {
    testWidgets('is described in one sentence for screen readers', (t) async {
      await t.pumpComponent(
        Center(
          child: card(
            role: PitchCardRole.captain,
            state: PitchCardState.live,
            minute: 63,
          ),
        ),
      );
      expect(
        find.bySemanticsLabel('Mensah, captain, 7.2, playing, 63′'),
        findsOneWidget,
      );
    });

    testWidgets('does not reveal a hidden pick', (t) async {
      await t.pumpComponent(Center(child: card(state: PitchCardState.hidden)));
      expect(find.text('Mensah'), findsNothing);
      expect(find.bySemanticsLabel('Not locked yet'), findsOneWidget);
    });

    testWidgets('drops the opponent line above 130% text', (t) async {
      await t.pumpComponent(Center(child: card()), textScale: 1.3);
      expect(find.text('ZAM (A)'), findsOneWidget);
      await t.pumpComponent(Center(child: card()), textScale: 1.4);
      expect(find.text('ZAM (A)'), findsNothing);
    });

    testWidgets('can be tapped', (t) async {
      var taps = 0;
      await t.pumpComponent(Center(child: card(onTap: () => taps++)));
      await t.tap(find.byType(PlayerPitchCard));
      expect(taps, 1);
    });
  });

  testWidgets('PriceTag says the direction in words', (t) async {
    await t.pumpComponent(
      const Column(
        children: [
          PriceTag(priceTenths: 61, deltaTenths: 3),
          PriceTag(priceTenths: 137, deltaTenths: -1),
          PriceTag(priceTenths: 40),
        ],
      ),
    );
    expect(find.bySemanticsLabel('6.1M, up 0.3'), findsOneWidget);
    expect(find.bySemanticsLabel('13.7M, down 0.1'), findsOneWidget);
    expect(find.bySemanticsLabel('4.0M'), findsOneWidget);
  });

  testWidgets('BudgetBar explains an overspend', (t) async {
    await t.pumpComponent(
      const BudgetBar(bankTenths: -12, budgetTenths: 1000),
    );
    expect(find.text('Over budget by 1.2M'), findsOneWidget);
    expect(find.text('Money left'), findsNothing);
  });

  testWidgets('FixtureTicker handles a week without a match', (t) async {
    await t.pumpComponent(
      const FixtureTicker(
        fixtures: [(opponent: 'ZAM (A)', difficulty: 5), null],
      ),
    );
    expect(
      find.bySemanticsLabel('ZAM (A), difficulty 5 of 5'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('No match'), findsOneWidget);
  });

  testWidgets('PercentileBar accepts both ends of the scale', (t) async {
    for (final value in [0, 100]) {
      await t.pumpComponent(
        PercentileBar(metric: 'Goals', value: '0.4', percentile: value),
      );
      expect(find.text('$value'), findsOneWidget);
    }
  });

  testWidgets('buttons are at least 48 high, and null disables them', (
    t,
  ) async {
    await t.pumpComponent(
      const Center(child: AppButton(label: 'Go', onPressed: null)),
    );
    expect(
      t.getSize(find.byType(TextButton)).height,
      greaterThanOrEqualTo(48),
    );
    expect(t.widget<TextButton>(find.byType(TextButton)).enabled, isFalse);
  });

  // An overflow anywhere in the gallery throws and fails these.
  for (final scale in [1.0, 1.3, 2.0]) {
    for (final direction in TextDirection.values) {
      testWidgets('fits 360 wide at ${scale}x, ${direction.name}', (t) async {
        await t.pumpComponent(
          const GalleryScreen(),
          textScale: scale,
          height: 6000,
          direction: direction,
        );
        expect(t.takeException(), isNull);
      });
    }
  }
}
