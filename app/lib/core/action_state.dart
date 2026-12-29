import 'package:app/core/app_failure.dart';

/// A button press that takes time and can fail.
typedef ActionState = ({bool isBusy, String? failureCode});

const ActionState idleAction = (isBusy: false, failureCode: null);

/// Runs [action] once at a time and reports its progress. Null when it failed.
Future<T?> runAction<T>(
  Future<T> Function() action, {
  required ActionState current,
  required void Function(ActionState state) onChange,
}) async {
  if (current.isBusy) return null;
  onChange((isBusy: true, failureCode: null));
  try {
    final result = await action();
    onChange(idleAction);
    return result;
  } on AppFailure catch (failure) {
    onChange((isBusy: false, failureCode: failure.code));
    return null;
  }
}
