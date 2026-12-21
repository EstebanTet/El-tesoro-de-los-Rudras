/// Outcome of a login attempt. [error] is a translation key.
class RaLoginResult {
  const RaLoginResult({required this.ok, this.error});

  final bool ok;
  final String? error;
}
