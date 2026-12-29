import 'package:app/domain/models/leagues.dart';

/// The running break, or else the next one. Null after the last one.
InternationalBreak? currentBreak(
  List<InternationalBreak> breaks,
  DateTime now,
) {
  for (final item in breaks) {
    if (now.isBefore(item.endsOn.add(const Duration(days: 1)))) return item;
  }
  return null;
}

/// The match to show first: the newest that was played in this break, or else
/// its first one. Null when the user does not count in it.
CountryMatch? featuredMatch(
  List<CountryMatch> matches,
  InternationalBreak item,
  DateTime now,
) {
  final own = matches.where((match) => match.breakId == item.id);
  return own.where((match) => !match.kicksOffAt.isAfter(now)).lastOrNull ??
      own.firstOrNull;
}
