import 'package:flutter_test/flutter_test.dart';
import 'package:sector_space_mod_manager/main.dart';

void main() {
  test('ModManifest reads expected fields', () {
    final manifest = ModManifest.fromJson({
      'id': 'example_mod',
      'name': 'Example Mod',
      'version': '1.2.3',
      'author': 'SSMM',
      'priority': 10,
    });

    expect(manifest.id, 'example_mod');
    expect(manifest.name, 'Example Mod');
    expect(manifest.version, '1.2.3');
    expect(manifest.author, 'SSMM');
    expect(manifest.priority, 10);
  });
}
