import 'package:app/core/app_failure.dart';
import 'package:app/core/clock/clock_provider.dart';
import 'package:app/core/format/price_format.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/team.dart';
import 'package:app/features/team/application/edit_squad_controller.dart';
import 'package:app/features/team/presentation/team_card.dart';
import 'package:app/features/team/presentation/team_text.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'player_picker.freezed.dart';
part 'player_picker.g.dart';

@freezed
abstract class PickerFilter with _$PickerFilter {
  const factory PickerFilter({
    required Position position,
    @Default('') String query,
  }) = _PickerFilter;
}

@riverpod
class PickerFilterController extends _$PickerFilterController {
  @override
  PickerFilter build(Position first) => PickerFilter(position: first);

  void setPosition(Position position) =>
      state = state.copyWith(position: position);

  void setQuery(String query) => state = state.copyWith(query: query.trim());
}

/// A simple list to choose a player from. The market (P17) replaces it.
Future<MarketPlayer?> showPlayerPicker(
  BuildContext context,
  List<Position> positions,
) => showModalBottomSheet<MarketPlayer>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.base,
  builder: (_) => _PlayerPicker(positions: positions),
);

class _PlayerPicker extends ConsumerStatefulWidget {
  const _PlayerPicker({required this.positions});

  final List<Position> positions;

  @override
  ConsumerState<_PlayerPicker> createState() => _PlayerPickerState();
}

class _PlayerPickerState extends ConsumerState<_PlayerPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final filters = pickerFilterControllerProvider(widget.positions.first);
    final filter = ref.watch(filters);
    final controller = ref.read(filters.notifier);
    final draft = ref.watch(
      editSquadControllerProvider.select((state) => state.draft),
    );
    final search = playerSearchProvider(
      draft.original.gameweekId,
      filter.position,
      filter.query,
    );
    final now = ref.watch(clockProvider).now();

    return Padding(
      padding: EdgeInsets.only(
        top: AppSpacing.md,
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: AppTextField(
              label: l10n.searchPlayers,
              controller: _search,
              onChanged: controller.setQuery,
            ),
          ),
          if (widget.positions.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                0,
              ),
              child: Wrap(
                spacing: AppSpacing.xs,
                children: [
                  for (final position in widget.positions)
                    ChoiceChip(
                      label: Text(l10n.positionName(position)),
                      selected: position == filter.position,
                      onSelected: (_) => controller.setPosition(position),
                    ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: switch (ref.watch(search)) {
              AsyncData(value: []) => EmptyState(
                icon: Icons.search_off,
                message: l10n.noPlayersFound,
              ),
              AsyncData(:final value) => ListView.builder(
                itemCount: value.length,
                itemBuilder: (context, index) => _PlayerTile(
                  player: value[index],
                  reason: draft.contains(value[index].player.playerId)
                      ? l10n.draftAlreadyIn
                      : value[index].player.isLockedAt(now)
                      ? l10n.locked
                      : null,
                ),
              ),
              AsyncError(:final error) => EmptyState(
                icon: Icons.cloud_off,
                message: l10n.failureText(
                  error is AppFailure ? error.code : FailureCodes.unknown,
                ),
                actionLabel: l10n.tryAgain,
                onAction: () => ref.invalidate(search),
              ),
              _ => ListView(
                children: [
                  for (var i = 0; i < 6; i++)
                    const SkeletonBlock(shape: SkeletonShape.row),
                ],
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _PlayerTile extends StatelessWidget {
  const _PlayerTile({required this.player, required this.reason});

  final MarketPlayer player;

  /// Why he cannot be chosen, or null.
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final info = player.info;
    return ListTile(
      enabled: reason == null,
      onTap: () => Navigator.pop(context, player),
      title: Text(
        info.name,
        style: AppText.body.copyWith(
          color: reason == null ? null : AppColors.muted,
        ),
      ),
      subtitle: Text(
        l10n.playerSummary(
          info.clubShortName,
          reason ?? opponentText(l10n, info),
        ),
        style: AppText.label.copyWith(color: AppColors.muted),
      ),
      trailing: Text(
        formatPrice(l10n, player.player.priceTenths),
        style: AppText.label,
      ),
    );
  }
}
