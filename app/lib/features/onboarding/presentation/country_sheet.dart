import 'package:app/design_system/design_system.dart';
import 'package:app/domain/country_codes.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Returns the chosen country code, or null when the sheet was closed.
Future<String?> showCountrySheet(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.base,
      builder: (_) => const _CountrySheet(),
    );

class _CountrySheet extends StatefulWidget {
  const _CountrySheet();

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final countries = [
      for (final code in countryCodes) (code: code, name: l10n.countryName(code)),
    ]..sort((a, b) => a.name.compareTo(b.name));
    return Padding(
      padding: EdgeInsets.only(
        top: AppSpacing.md,
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: AppTextField(
              label: l10n.countrySearch,
              controller: _search,
            ),
          ),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: _search,
              builder: (context, search, _) {
                final query = search.text.trim().toLowerCase();
                final matches = countries
                    .where((c) => c.name.toLowerCase().contains(query))
                    .toList();
                return ListView.builder(
                  itemCount: matches.length,
                  itemBuilder: (context, index) => ListTile(
                    title: Text(matches[index].name, style: AppText.body),
                    onTap: () => Navigator.pop(context, matches[index].code),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
