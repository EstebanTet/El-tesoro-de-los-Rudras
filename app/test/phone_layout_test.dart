import 'package:dsnes/core/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('phone layout is saved and read back, landscape by default', () {
    expect(const AppConfig().phoneLayout, PhoneLayout.landscape);
    final c = const AppConfig().copyWith(phoneLayout: PhoneLayout.portrait);
    expect(
      AppConfig.decode(c.encodeForStorage()).phoneLayout,
      PhoneLayout.portrait,
    );
    expect(
      AppConfig.decode('{"phoneLayout":"portrait","oneScreen":"bogus"}').phoneLayout,
      PhoneLayout.landscape,
    );
  });
}
