import 'package:app/core/app_failure.dart';
import 'package:app/core/session/account_repository.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/domain/rules/sign_up_rules.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'sign_in_controller.freezed.dart';
part 'sign_in_controller.g.dart';

@freezed
abstract class SignInState with _$SignInState {
  const factory SignInState({
    @Default(false) bool isOver16,
    @Default(false) bool isBusy,

    /// Null until a code was sent.
    String? codeSentTo,
    String? failureCode,
  }) = _SignInState;
}

@riverpod
class SignInController extends _$SignInController {
  @override
  SignInState build() => const SignInState();

  void setOver16({required bool value}) =>
      state = state.copyWith(isOver16: value, failureCode: null);

  void changeEmail() =>
      state = state.copyWith(codeSentTo: null, failureCode: null);

  /// Nothing leaves the phone before the age is confirmed.
  Future<void> sendCode(String input) async {
    final email = input.trim();
    if (!state.isOver16) return _fail(FailureCodes.ageRequired);
    if (!isValidEmail(email)) return _fail(FailureCodes.invalidEmail);
    await _run(() async {
      await ref.read(accountRepositoryProvider).sendCode(email);
      if (ref.mounted) state = state.copyWith(codeSentTo: email);
    });
  }

  Future<void> confirmCode(String input) async {
    final email = state.codeSentTo;
    if (email == null) return;
    final accounts = ref.read(accountRepositoryProvider);
    final session = ref.read(sessionControllerProvider.notifier);
    await _run(() async {
      // A code works once. If only the step after it failed, repeat that one.
      if (!accounts.isSignedIn) await accounts.verifyCode(email, input.trim());
      await session.refresh();
    });
  }

  void _fail(String code) => state = state.copyWith(failureCode: code);

  Future<void> _run(Future<void> Function() action) async {
    if (state.isBusy) return;
    state = state.copyWith(isBusy: true, failureCode: null);
    String? failureCode;
    try {
      await action();
    } on AppFailure catch (failure) {
      failureCode = failure.code;
    }
    if (!ref.mounted) return;
    state = state.copyWith(isBusy: false, failureCode: failureCode);
  }
}
