import 'package:app/domain/models/leagues.dart';
import 'package:app/domain/rules/rivalry.dart';
import 'package:app/l10n/generated/app_localizations.dart';

extension LeaguesText on AppLocalizations {
  /// A country, or the team of small countries.
  String teamName(String country) =>
      country == worldTeam ? restOfTheWorld : countryName(country);

  /// The other team, or the average that a spare country plays against.
  String opponentName(String? country) =>
      country == null ? averageOfAll : teamName(country);

  String awardName(Award award) => switch (award) {
    Award.bestCaptain => awardBestCaptain,
    Award.worstBench => awardWorstBench,
    Award.bestFind => awardBestFind,
  };

  String themeName(ThemeWeek theme) => switch (theme.key) {
    'under_21' => themeUnder21,
    'beyond_big_five' => themeBeyondBigFive,
    'hidden_gems' => themeHiddenGems,
    'world_tour' => themeWorldTour,
    _ => theme.name,
  };

  /// Null for a theme that this version of the app does not know.
  String? themeHelp(ThemeWeek theme) => switch (theme.key) {
    'under_21' => themeUnder21Help,
    'beyond_big_five' => themeBeyondBigFiveHelp,
    'hidden_gems' => themeHiddenGemsHelp,
    'world_tour' => themeWorldTourHelp,
    _ => null,
  };

  String streakText(MatchResult result, int length) => switch (result) {
    MatchResult.won => streakWon(length),
    MatchResult.drawn => streakDrawn(length),
    MatchResult.lost => streakLost(length),
  };

  String resultText(MatchResult result) => switch (result) {
    MatchResult.won => resultWon,
    MatchResult.drawn => resultDrawn,
    MatchResult.lost => resultLost,
  };
}
