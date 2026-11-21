import 'package:clique/core/services/download/download_settings_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('download preferences persist on this device', () async {
    SharedPreferences.setMockInitialValues({});
    final service = DownloadSettingsService.instance;

    await service.save(
      wifiOnly: false,
      saveToGallery: true,
      quality: 'Data saver',
    );
    final saved = await service.load();

    expect(saved.wifiOnly, isFalse);
    expect(saved.saveToGallery, isTrue);
    expect(saved.quality, 'Data saver');
  });
}
