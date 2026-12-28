import 'package:dio/dio.dart';

/// The service would not take the reference pictures, whichever way they were
/// sent. The picture can still be drawn without them.
class ReferencesRefused implements Exception {
  const ReferencesRefused(this.cause);

  /// The service's answer to the first request.
  final DioException cause;

  @override
  String toString() => 'The service refused the reference images';
}

final _contentPolicy = RegExp(
  r'moderation|safety|content.?(?:policy|filter)|prohibited',
  caseSensitive: false,
);

/// Whether [error] says the request itself did not fit, so another form of it
/// may. A wrong key, an empty balance, a limit or a busy server would answer
/// the same again, and refused content stays refused.
bool refusesRequestForm(DioException error) {
  final response = error.response;
  return const [
        400,
        404,
        405,
        413,
        415,
        422,
        501,
      ].contains(response?.statusCode) &&
      !_contentPolicy.hasMatch('${response?.data ?? ''}');
}
