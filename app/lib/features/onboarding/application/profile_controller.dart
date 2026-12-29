import 'package:app/core/app_failure.dart';
import 'package:app/core/session/account_repository.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/domain/country_codes.dart';
import 'package:app/domain/rules/sign_up_rules.dart';
import 'package:flutter/widgets.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'profile_controller.freezed.dart';
part 'profile_controller.g.dart';

/// The country in the phone's language setting. Never the location.
@riverpod
String? deviceCountry(Ref ref) {
  final code = WidgetsBinding.instance.platformDispatcher.locale.countryCode;
  return countryCodes.contains(code) ? code : null;
}

@freezed
abstract class ProfileState with _$ProfileState {
  const factory ProfileState({
    String? countryCode,
    @Default(false) bool isBusy,
    String? failureCode,
    @Default(<String>[]) List<String> suggestions,
  }) = _ProfileState;
}

@riverpod
class ProfileController extends _$ProfileController {
  @override
  ProfileState build() =>
      ProfileState(countryCode: ref.watch(deviceCountryProvider));

  void setCountry(String? code) => state = state.copyWith(countryCode: code);

  Future<void> save(String input) async {
    if (state.isBusy) return;
    final username = input.trim();
    if (!isValidUsername(username)) {
      state = state.copyWith(
        failureCode: FailureCodes.usernameInvalid,
        suggestions: const [],
      );
      return;
    }
    final accounts = ref.read(accountRepositoryProvider);
    final session = ref.read(sessionControllerProvider.notifier);
    state = state.copyWith(
      isBusy: true,
      failureCode: null,
      suggestions: const [],
    );
    try {
      await accounts.createProfile(
        username: username,
        countryCode: state.countryCode,
      );
      await session.refresh();
      if (ref.mounted) state = state.copyWith(isBusy: false);
    } on AppFailure catch (failure) {
      final suggestions = failure.code == FailureCodes.usernameTaken
          ? await _suggestions(accounts, username)
          : const <String>[];
      if (!ref.mounted) return;
      state = state.copyWith(
        isBusy: false,
        failureCode: failure.code,
        suggestions: suggestions,
      );
    }
  }

  /// Suggestions only help. Without them the message is still correct.
  Future<List<String>> _suggestions(
    AccountRepository accounts,
    String taken,
  ) async {
    try {
      return await accounts.suggestUsernames(taken);
    } on AppFailure {
      return const [];
    }
  }
}
