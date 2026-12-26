import 'package:app/design_system/tokens.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter/widgets.dart';

/// The opponent is a short code such as "ZAM (A)". Difficulty is 1 to 5.
typedef TickerFixture = ({String opponent, int difficulty});

/// Upcoming gameweeks in order. A null entry means no match.
class FixtureTicker extends StatelessWidget {
  const FixtureTicker({required this.fixtures, super.key});

  final List<TickerFixture?> fixtures;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.xxs,
      runSpacing: AppSpacing.xxs,
      children: [for (final fixture in fixtures) _Cell(fixture: fixture)],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.fixture});

  final TickerFixture? fixture;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final fixture = this.fixture;
    final hasMatch = fixture != null;
    final color = hasMatch ? AppColors.onDifficulty : AppColors.muted;
    return Semantics(
      label: hasMatch
          ? l10n.fixtureLabel(fixture.opponent, fixture.difficulty)
          : l10n.statusNoMatch,
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 50),
        padding: const EdgeInsets.all(AppSpacing.xxs),
        decoration: BoxDecoration(
          color: hasMatch
              ? AppColors.difficulty[fixture.difficulty - 1]
              : AppColors.surface,
          borderRadius: const BorderRadius.all(AppRadius.chip),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              hasMatch ? fixture.opponent : l10n.noFixtureShort,
              style: AppText.micro.copyWith(color: color),
            ),
            Text(
              hasMatch ? '${fixture.difficulty}' : '',
              style: AppText.label.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
