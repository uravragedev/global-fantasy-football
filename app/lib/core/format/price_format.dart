import 'package:app/l10n/generated/app_localizations.dart';
import 'package:intl/intl.dart';

/// Formats tenths of a million: 61 becomes "6.1M", or "6,1M" in German.
String formatPrice(AppLocalizations l10n, int tenths) =>
    l10n.priceInMillions(formatOneDecimal(l10n, tenths / 10));

String formatOneDecimal(AppLocalizations l10n, double value) =>
    NumberFormat('0.0', l10n.localeName).format(value);
