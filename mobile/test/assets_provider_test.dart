import 'package:assetcare/features/assets/models/asset.dart';
import 'package:assetcare/features/assets/providers/assets_provider.dart';
import 'package:assetcare/features/assets/widgets/asset_qr.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_day2_apis.dart';

void main() {
  test('asset search/category, pagination, loading failure and retry use API results', () async {
    final api = FakeAssetsApi()..pageSize = 1;
    api.items.add(
      const Asset(
        id: 'second',
        assetCode: 'TEST-002',
        name: 'Device Beta',
        category: 'Other',
        location: 'Elsewhere',
        isActive: true,
      ),
    );
    final provider = AssetsProvider(api, isAdmin: false);
    await provider.load();
    expect(provider.assets.length, 1);
    expect(provider.hasMore, true);
    await provider.load(more: true);
    expect(provider.assets.length, 2);
    await provider.filter(search: 'Beta');
    expect(provider.assets.single.name, 'Device Beta');
    api.fail = true;
    await provider.refresh();
    expect(provider.error, isNotNull);
    api.fail = false;
    await provider.filter(search: '', category: 'Test equipment');
    expect(provider.assets.single.assetCode, 'TEST-001');
    provider.dispose();
    expect(provider.assets, isEmpty);
  });
  test('technician provider refuses mutations and QR payload contains only stable asset identity', () async {
    final provider = AssetsProvider(FakeAssetsApi(), isAdmin: false);
    await expectLater(provider.save({}), throwsException);
    expect(assetQrPayload('AST-001'), 'ASSETCARE:V1:AST-001');
    expect(() => assetQrPayload('../secret'), throwsFormatException);
    provider.dispose();
  });
}
