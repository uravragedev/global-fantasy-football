import 'package:app/core/app_failure.dart';
import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/domain/models/team.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'squad_repository.g.dart';

/// The user's squad. Every method can throw an [AppFailure] with a code from
/// docs/04 4.5.
abstract interface class SquadRepository {
  /// Null when the user has no squad this season.
  Future<Team?> fetchCurrent();

  /// Saves order and armbands. Returns the new version.
  Future<int> saveLineup(Squad squad);

  /// Saves an edited squad: whoever is new is bought, whoever is missing is
  /// sold.
  Future<void> saveSquad(
    Squad original, {
    required List<int> playerIds,
    required int captainId,
    required int viceCaptainId,
  });

  /// The most expensive matches first. The market (P17) replaces this.
  Future<List<MarketPlayer>> searchPlayers({
    required int gameweekId,
    required Position position,
    String query = '',
  });

  /// Creates a cheap legal squad for trying the app. P15 replaces this.
  Future<void> createTestSquad();
}

/// Set in `bootstrap`.
@Riverpod(keepAlive: true)
SquadRepository squadRepository(Ref ref) => throw UnimplementedError();

/// Used when a build has no Supabase key.
class UnconfiguredSquadRepository implements SquadRepository {
  const UnconfiguredSquadRepository();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw const AppFailure(FailureCodes.notConfigured);
}
