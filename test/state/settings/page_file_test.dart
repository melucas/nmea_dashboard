import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/settings/page.dart';
import 'package:nmea_dashboard/state/settings/page_templates.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Pilot template round trips through JSON without replacing existing pages', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = PageSettings(await SharedPreferences.getInstance(), '[]');
    settings.replacePages([PageTemplate.sailing.createPage(), PageTemplate.pilot.createPage()]);
    final decoded = PageSettings.parseFile(settings.exportFile());
    expect(decoded.last.layout, 'pilot');
    expect(decoded.first.layout, 'windReadouts');
    settings.importPages(decoded, replace: false);
    expect(settings.dataPageSpecs.length, 4);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late PageSettings settings;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    settings = PageSettings(prefs, '[{"name":"Old","cells":[],"layout":"wind"}]');
  });

  test('page file round trips all template options with new local identities', () {
    final page = PageTemplate.routeNavigation.createPage();
    settings.replacePages([page, PageTemplate.multiWind.createPage()]);
    settings.setStartupPage(page.key);
    final exported = settings.exportFile();
    final decoded = PageSettings.parseFile(exported);
    expect(decoded.first.toJson(), page.toJson());
    expect(decoded.first.key, isNot(page.key));
    expect(decoded.first.windCells!.first.key, isNot(page.windCells!.first.key));
    settings.importPages(decoded, replace: false);
    expect(settings.dataPageSpecs.length, 4);
    expect(settings.dataPageSpecs.where((page) => page.startup).length, 1);
    settings.importPages(decoded, replace: true);
    expect(settings.dataPageSpecs.length, 2);
    expect(settings.dataPageSpecs.first.key, isNot(decoded.first.key));
    expect(PageSettings(prefs, '[]').dataPageSpecs.first.startup, isTrue);
  });

  test('invalid/unsupported file does not change current settings', () {
    final before = settings.toJson();
    for (final text in [
      '{',
      '{}',
      '[]',
      '{"format":"nmea-dashboard-pages","version":2,"pages":[]}',
      '{"format":"nmea-dashboard-pages","version":1,"pages":[{"name":42,"cells":[]}]}',
      '{"format":"nmea-dashboard-pages","version":1,"pages":[{"name":"New","cells":[],"layout":"future"}]}',
    ]) {
      expect(() => PageSettings.parseFile(text), throwsFormatException);
      expect(settings.toJson(), before);
    }
    expect(PageSettings.parseFile(settings.toClipboard()).single.name, 'Old');
    expect(PageSettings.parseFile(settings.toJson()).single.name, 'Old');
  });

  test('startup and visibility survive reorder, editing and restart; last visible stays', () {
    final a = PageTemplate.wind.createPage();
    final b = PageTemplate.sailing.createPage();
    settings.replacePages([a, b]);
    settings.setStartupPage(b.key);
    settings.setPage(b); // Saving the same object must not erase its startup flag.
    expect(b.startup, isTrue);
    expect(settings.startupPageIndex, 1);
    expect(settings.setPageVisible(a.key, false), isTrue);
    expect(settings.setPageVisible(b.key, false), isFalse);
    expect(settings.visiblePageSpecs.single, b);
    settings.selectPage(0);
    expect(settings.selectedPageIndex, 0);
    settings.replacePages([b, a]);
    final restarted = PageSettings(prefs, '[]');
    expect(restarted.startupPageIndex, 0);
    expect(restarted.visiblePageSpecs.single.name, b.name);
    expect(restarted.dataPageSpecs.last.visible, isFalse);
    final export = jsonDecode(settings.exportFile());
    expect(export['pages'][1]['visible'], isFalse);
  });
}
