import 'package:app/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Every shared component on one page. Staging builds only, so its sample
/// text is not translated. All names and numbers are invented.
class GalleryScreen extends StatelessWidget {
  const GalleryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Section('Pitch cards', PitchCardSamples()),
              const _Section(
                'Budget',
                Column(
                  children: [
                    BudgetBar(bankTenths: 145, budgetTenths: 1000),
                    SizedBox(height: AppSpacing.md),
                    BudgetBar(bankTenths: -12, budgetTenths: 1000),
                  ],
                ),
              ),
              _Section(
                'Players',
                Column(
                  children: [
                    PlayerRow(
                      name: 'Mensah',
                      meta: 'FWD, South Africa, tier E',
                      priceTenths: 61,
                      deltaTenths: 3,
                      form: 7.4,
                      primary: Colors.amber,
                      secondary: Colors.black,
                      pattern: ShirtPattern.hoops,
                      trailing: IconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.star_border),
                        tooltip: 'Add to watchlist',
                      ),
                    ),
                    const PlayerRow(
                      name: 'Van den Bergh-Kowalski',
                      meta: 'MID, Belgium, tier B',
                      priceTenths: 94,
                      deltaTenths: -2,
                      form: 4,
                      primary: Colors.indigo,
                      secondary: Colors.white,
                      pattern: ShirtPattern.sash,
                      isSelected: true,
                      badge: StatusBadge(status: PlayerStatus.doubtful),
                    ),
                  ],
                ),
                isFullWidth: true,
              ),
              const _Section(
                'Prices',
                Wrap(
                  spacing: AppSpacing.lg,
                  runSpacing: AppSpacing.xs,
                  children: [
                    PriceTag(priceTenths: 46),
                    PriceTag(
                      priceTenths: 55,
                      deltaTenths: 3,
                      history: [48, 49, 49, 52, 55],
                    ),
                    PriceTag(priceTenths: 137, deltaTenths: -1),
                  ],
                ),
              ),
              _Section(
                'Status',
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final status in PlayerStatus.values)
                      StatusBadge(status: status),
                  ],
                ),
              ),
              const _Section(
                'Fixtures',
                FixtureTicker(
                  fixtures: [
                    (opponent: 'ZAM (A)', difficulty: 1),
                    (opponent: 'PYR (H)', difficulty: 2),
                    null,
                    (opponent: 'SMO (A)', difficulty: 3),
                    (opponent: 'ISM (H)', difficulty: 4),
                    (opponent: 'AHL (A)', difficulty: 5),
                  ],
                ),
              ),
              const _Section(
                'Percentiles',
                Column(
                  children: [
                    PercentileBar(
                      metric: 'xG est. per 90',
                      value: '0.51',
                      percentile: 84,
                      minutesSample: 1240,
                    ),
                    SizedBox(height: AppSpacing.sm),
                    PercentileBar(
                      metric: 'Key passes per 90',
                      value: '0.80',
                      percentile: 31,
                    ),
                  ],
                ),
              ),
              _Section(
                'Buttons',
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final kind in AppButtonKind.values)
                      AppButton(
                        label: kind.name,
                        kind: kind,
                        onPressed: () {},
                      ),
                    const AppButton(label: 'disabled', onPressed: null),
                  ],
                ),
              ),
              _Section(
                'Empty',
                EmptyState(
                  icon: Icons.groups_outlined,
                  message:
                      'Football is better with rivals. '
                      'Start a league or join one.',
                  actionLabel: 'Create a league',
                  onAction: () {},
                ),
              ),
              const _Section(
                'Loading',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBlock(shape: SkeletonShape.row),
                    SkeletonBlock(shape: SkeletonShape.card),
                    SizedBox(height: AppSpacing.xs),
                    SkeletonBlock(shape: SkeletonShape.chart),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.child, {this.isFullWidth = false});

  final String title;
  final Widget child;
  final bool isFullWidth;

  @override
  Widget build(BuildContext context) {
    const side = EdgeInsets.symmetric(horizontal: AppSpacing.md);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: side.copyWith(bottom: AppSpacing.sm),
            child: Text(title, style: AppText.title),
          ),
          Padding(padding: isFullWidth ? EdgeInsets.zero : side, child: child),
        ],
      ),
    );
  }
}

/// All ten card states on a pitch.
class PitchCardSamples extends StatelessWidget {
  const PitchCardSamples({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: const BoxDecoration(
        color: AppColors.pitch,
        borderRadius: BorderRadius.all(AppRadius.card),
      ),
      child: const Wrap(
        alignment: WrapAlignment.center,
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.sm,
        children: [
          PlayerPitchCard(
            name: 'Okonkwo',
            value: '6.1M',
            detail: 'ZAM (A)',
            primary: Colors.red,
            secondary: Colors.white,
            pattern: ShirtPattern.stripe,
          ),
          PlayerPitchCard(
            name: 'Mensah',
            value: '18.0',
            detail: 'PYR (H)',
            primary: Colors.amber,
            secondary: Colors.black,
            pattern: ShirtPattern.hoops,
            role: PitchCardRole.captain,
          ),
          PlayerPitchCard(
            name: 'Lindqvist',
            value: '5.4M',
            detail: 'AIK (H)',
            primary: Colors.green,
            secondary: Colors.white,
            pattern: ShirtPattern.halves,
            role: PitchCardRole.vice,
          ),
          PlayerPitchCard(
            name: 'Restrepo',
            value: '12.4',
            detail: 'CAL (A)',
            primary: Colors.teal,
            secondary: Colors.yellow,
            pattern: ShirtPattern.sash,
            role: PitchCardRole.spotlight,
          ),
          PlayerPitchCard(
            name: 'Tanaka',
            value: '2.0',
            detail: 'KOB (H)',
            primary: Colors.deepOrange,
            secondary: Colors.indigo,
            pattern: ShirtPattern.yoke,
            state: PitchCardState.locked,
          ),
          PlayerPitchCard(
            name: 'Hassan',
            value: '15.0',
            detail: 'SMO (H)',
            primary: Colors.white,
            secondary: Colors.red,
            pattern: ShirtPattern.sleeves,
            state: PitchCardState.live,
            minute: 63,
          ),
          PlayerPitchCard(
            name: 'Kessler',
            value: '0.0',
            detail: '',
            primary: Colors.grey,
            secondary: Colors.red,
            pattern: ShirtPattern.stripes,
            state: PitchCardState.blank,
          ),
          PlayerPitchCard(
            name: 'Delacourt',
            value: '7.0M',
            detail: 'LIL (A)',
            primary: Colors.indigo,
            secondary: Colors.red,
            state: PitchCardState.unavailable,
          ),
          PlayerPitchCard(
            name: 'Bertolini-Rossi',
            value: '5.3M',
            detail: 'ROM (A)',
            primary: Colors.purple,
            secondary: Colors.white,
            state: PitchCardState.dragging,
          ),
          PlayerPitchCard(
            name: '',
            value: '',
            detail: '',
            primary: Colors.grey,
            secondary: Colors.grey,
            state: PitchCardState.hidden,
          ),
        ],
      ),
    );
  }
}
