import 'package:dsnes/settings/shader_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _entry(String id, String name) =>
    {'id': id, 'name': name, 'bundled': true};

void main() {
  test('the list is sorted by name, ignoring case', () {
    final catalog = ShaderCatalog.fromMap({
      'available': true,
      'items': [
        _entry('bundled/zfast-lcd', 'zfast LCD'),
        _entry('bundled/smaa-bicubic', 'SMAA + bicubic'),
        _entry('bundled/scalefx', 'ScaleFX'),
        _entry('bundled/sharp-bilinear', 'Sharp bilinear'),
        _entry('bundled/4xbrz', '4xBRZ'),
        _entry('bundled/crt-easymode', 'CRT easymode'),
      ],
    });

    expect(catalog.items.map((e) => e.name), [
      '4xBRZ',
      'CRT easymode',
      'ScaleFX',
      'Sharp bilinear',
      'SMAA + bicubic',
      'zfast LCD',
    ]);
  });

  test('a preset imported from a folder is sorted with the others', () {
    final catalog = ShaderCatalog.fromMap({
      'items': [
        _entry('bundled/zfast-lcd', 'zfast LCD'),
        {'id': 'imported/lab/lab.slangp', 'name': 'lab/lab', 'bundled': false},
        _entry('bundled/4xbrz', '4xBRZ'),
      ],
    });

    expect(catalog.items.map((e) => e.name), ['4xBRZ', 'lab/lab', 'zfast LCD']);
  });

  test('turning shaders on picks sharp bilinear first, not the first by name', () {
    final catalog = ShaderCatalog.fromMap({
      'items': [
        _entry('bundled/4xbrz', '4xBRZ'),
        _entry('bundled/sharp-bilinear', 'Sharp bilinear'),
      ],
    });

    expect(catalog.items.first.id, 'bundled/4xbrz');
    expect(catalog.defaultId, 'bundled/sharp-bilinear');
  });

  test('without sharp bilinear the default is the first of the list', () {
    final catalog = ShaderCatalog.fromMap({
      'items': [_entry('bundled/b', 'B'), _entry('bundled/a', 'A')],
    });

    expect(catalog.defaultId, 'bundled/a');
  });

  test('an empty catalog has no default', () {
    expect(ShaderCatalog.fromMap({}).defaultId, isNull);
    expect(const ShaderCatalog().defaultId, isNull);
  });
}
