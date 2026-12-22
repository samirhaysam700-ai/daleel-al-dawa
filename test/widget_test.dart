import 'package:daleel_al_dawa/data/clinical_monographs.dart';
import 'package:daleel_al_dawa/models/drug.dart';
import 'package:daleel_al_dawa/services/app_update_service.dart';
import 'package:daleel_al_dawa/services/drug_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Drug parses JSON and builds image URL', () {
    final drug = Drug.fromJson({
      'id': 2973,
      'name': 'concor 10mg 30 f.c. tablets',
      'arabic': 'كونكور 10مجم 30 قرص',
      'active': 'bisoprolol fumarate',
      'company': 'amoun',
      'price': '99',
      'oldprice': '70.5',
      'barcode': '6221025032362',
    });
    expect(drug.displayName, 'كونكور 10مجم 30 قرص');
    expect(drug.imageUrl, contains('concor'));

    final info = ClinicalMonographs.resolve(drug);
    expect(info.indications, isNotEmpty);
    expect(info.dosage, isNotEmpty);
    expect(info.contraindications, isNotEmpty);
  });

  test('OCR candidate extractor filters noise words and prioritizes brand names', () {
    final cands = DrugApiService.extractMedicineCandidates(
      'Film Coated Tablets 10mg\nConcor 10mg\nBisoprolol\n6221025032362\nKeep out of reach of children',
    );
    expect(cands.first, '6221025032362');
    expect(cands, contains('Concor'));
    expect(cands, isNot(contains('Tablets')));
  });

  test('SemVer comparison works accurately for updates', () {
    expect(AppUpdateService.compareSemVer('1.1.0', '1.0.0'), greaterThan(0));
    expect(AppUpdateService.compareSemVer('v1.0.0', '1.0.0'), equals(0));
    expect(AppUpdateService.compareSemVer('1.0.0', '1.0.1'), lessThan(0));
  });
}
