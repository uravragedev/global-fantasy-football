import 'package:app/core/format/price_format.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/team.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Draws a player of the squad with the design system card.
class TeamCard extends StatelessWidget {
  const TeamCard({
    required this.info,
    required this.priceTenths,
    this.role = PitchCardRole.none,
    this.isLocked = false,
    this.isDragging = false,
    this.onTap,
    super.key,
  });

  final PlayerInfo info;
  final int priceTenths;
  final PitchCardRole role;
  final bool isLocked;
  final bool isDragging;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PlayerPitchCard(
      name: info.surname,
      value: formatPrice(l10n, priceTenths),
      detail: opponentText(l10n, info),
      primary: Color(info.primaryColour),
      secondary: Color(info.secondaryColour),
      // Clubs with similar colours still look different.
      pattern: ShirtPattern.values[info.clubId % ShirtPattern.values.length],
      role: role,
      state: switch (info) {
        _ when isDragging => PitchCardState.dragging,
        _ when isLocked => PitchCardState.locked,
        PlayerInfo(isUnavailable: true) => PitchCardState.unavailable,
        PlayerInfo(opponent: null) => PitchCardState.blank,
        _ => PitchCardState.normal,
      },
      onTap: onTap,
    );
  }
}

String opponentText(AppLocalizations l10n, PlayerInfo info) =>
    switch (info.opponent) {
      null => l10n.statusNoMatch,
      final opponent when info.isHome => l10n.opponentHome(opponent),
      final opponent => l10n.opponentAway(opponent),
    };
