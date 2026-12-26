import 'package:app/design_system/components/shirt.dart';
import 'package:app/design_system/tokens.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

enum PitchCardRole { none, captain, vice, spotlight }

enum PitchCardState {
  normal,
  locked,
  live,

  /// The club has no fixture this gameweek.
  blank,

  /// Injured, suspended or left.
  unavailable,
  dragging,

  /// A rival's pick that has not locked yet.
  hidden,
}

/// The 64 x 84 card on the pitch.
///
/// Large text would not fit, so text stops growing at 1.5x and the last line
/// is dropped above 1.3x. The list view of the lineup has no such limit.
class PlayerPitchCard extends StatelessWidget {
  const PlayerPitchCard({
    required this.name,
    required this.value,
    required this.detail,
    required this.primary,
    required this.secondary,
    this.pattern = ShirtPattern.plain,
    this.role = PitchCardRole.none,
    this.state = PitchCardState.normal,
    this.minute,
    this.onTap,
    super.key,
  });

  static const size = Size(64, 84);

  /// Surname.
  final String name;

  /// Points or price, already formatted.
  final String value;

  /// Next opponent, for example "ZAM (A)".
  final String detail;
  final Color primary;
  final Color secondary;
  final ShirtPattern pattern;
  final PitchCardRole role;
  final PitchCardState state;

  /// Shown in place of [detail] while the match is live.
  final int? minute;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (state == PitchCardState.hidden) {
      return Semantics(
        label: l10n.notLockedYet,
        child: const _Frame(
          state: PitchCardState.hidden,
          child: Center(
            child: Icon(
              Icons.visibility_off_outlined,
              color: AppColors.muted,
              size: 24,
            ),
          ),
        ),
      );
    }

    final showsDetail = MediaQuery.textScalerOf(context).scale(10) <= 13;
    final detailText = switch (state) {
      PitchCardState.live when minute != null => l10n.minutePlayed(minute!),
      PitchCardState.blank => l10n.statusNoMatch,
      _ => detail,
    };
    final card = _Frame(
      state: state,
      child: Stack(
        children: [
          Column(
            children: [
              Row(
                children: [
                  _RoleMark(role: role),
                  const Spacer(),
                  Text(value, style: AppText.micro, maxLines: 1),
                ],
              ),
              Expanded(
                child: Shirt(
                  primary: primary,
                  secondary: secondary,
                  pattern: pattern,
                ),
              ),
              Text(
                name,
                style: AppText.micro.copyWith(
                  fontWeight: FontWeight.w600,
                  // Narrower letters keep more of the name at large text sizes.
                  fontFamily: showsDetail ? null : 'Barlow Condensed',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (showsDetail)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (state == PitchCardState.live) const _LiveDot(),
                    Flexible(
                      child: Text(
                        detailText,
                        style: AppText.micro.copyWith(
                          color: state == PitchCardState.live
                              ? AppColors.live
                              : AppColors.muted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (state == PitchCardState.locked)
            const _CornerIcon(Icons.lock, AppColors.text),
          if (state == PitchCardState.unavailable)
            const _CornerIcon(Icons.error, AppColors.down),
        ],
      ),
    );

    return Semantics(
      button: onTap != null,
      label: l10n.pitchCardLabel(
        name,
        role.name,
        value,
        state.name,
        detailText,
      ),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.5,
          child: state == PitchCardState.blank
              ? Opacity(opacity: 0.6, child: card)
              : card,
        ),
      ),
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.state, required this.child});

  final PitchCardState state;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDragging = state == PitchCardState.dragging;
    final border = switch (state) {
      PitchCardState.dragging => AppColors.accent,
      PitchCardState.live => AppColors.live,
      PitchCardState.unavailable => AppColors.down,
      PitchCardState.hidden => AppColors.line,
      _ => Colors.transparent,
    };
    return Transform.scale(
      scale: isDragging ? 1.06 : 1,
      child: Container(
        width: PlayerPitchCard.size.width,
        height: PlayerPitchCard.size.height,
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: border, width: 1.5),
          borderRadius: BorderRadius.all(
            state == PitchCardState.locked
                ? const Radius.circular(2) // the "flat edge" of a locked card
                : AppRadius.chip,
          ),
          boxShadow: [
            if (isDragging)
              const BoxShadow(
                color: AppColors.shadow,
                blurRadius: 12,
                offset: Offset(0, 6),
              ),
          ],
        ),
        child: child,
      ),
    );
  }
}

class _RoleMark extends StatelessWidget {
  const _RoleMark({required this.role});

  final PitchCardRole role;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final Widget mark;
    switch (role) {
      case PitchCardRole.none:
        return const SizedBox.shrink();
      case PitchCardRole.spotlight:
        mark = const Icon(Icons.star, size: 12, color: AppColors.onAccent);
      case PitchCardRole.captain:
      case PitchCardRole.vice:
        mark = Text(
          role == PitchCardRole.captain
              ? l10n.captainShort
              : l10n.viceCaptainShort,
          style: AppText.micro.copyWith(
            color: AppColors.onAccent,
            fontWeight: FontWeight.w600,
            height: 1,
          ),
          textScaler: TextScaler.noScaling,
        );
    }
    return Container(
      width: 16,
      height: 16,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.accent,
        shape: BoxShape.circle,
      ),
      child: mark,
    );
  }
}

class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      margin: const EdgeInsetsDirectional.only(end: 3),
      decoration: const BoxDecoration(
        color: AppColors.live,
        shape: BoxShape.circle,
      ),
    );
  }
}

class _CornerIcon extends StatelessWidget {
  const _CornerIcon(this.icon, this.color);

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return PositionedDirectional(
      end: 0,
      top: 20,
      child: Icon(icon, size: 14, color: color),
    );
  }
}
