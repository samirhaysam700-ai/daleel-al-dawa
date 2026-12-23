import 'package:daleel_al_dawa/data/clinical_monographs.dart';
import 'package:daleel_al_dawa/models/drug.dart';
import 'package:daleel_al_dawa/services/app_update_service.dart';
import 'package:daleel_al_dawa/services/drug_api_service.dart';
import 'package:daleel_al_dawa/services/ocr_service.dart';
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

  test('OCR candidate extractor keeps multi-word brand names intact and ranks largest text first', () {
    final boxes = [
      const OcrTextBox(x: 0.2, y: 0.35, w: 0.18, h: 0.06, text: 'Hair', confidence: 0.97),
      const OcrTextBox(x: 0.4, y: 0.355, w: 0.18, h: 0.06, text: 'Plus', confidence: 0.96),
      const OcrTextBox(x: 0.6, y: 0.36, w: 0.20, h: 0.06, text: 'Back', confidence: 0.98),
      const OcrTextBox(x: 0.3, y: 0.44, w: 0.35, h: 0.03, text: 'Scalp Lotion', confidence: 0.95),
      const OcrTextBox(x: 0.25, y: 0.62, w: 0.25, h: 0.032, text: 'Minoxidil', confidence: 0.96),
      const OcrTextBox(x: 0.55, y: 0.62, w: 0.1, h: 0.032, text: '5%', confidence: 0.95),
      const OcrTextBox(x: 0.28, y: 0.75, w: 0.4, h: 0.02, text: 'For external use only', confidence: 0.92),
      const OcrTextBox(x: 0.35, y: 0.85, w: 0.25, h: 0.02, text: 'For men only', confidence: 0.91),
    ];
    final cands = DrugApiService.extractMedicineCandidates(
      'Hair Plus Back\nScalp Lotion\nMinoxidil 5%\nFor external use only\nFor men only',
      boxes: boxes,
    );
    expect(cands.first, 'Hair Plus Back');
    expect(cands, contains('Minoxidil'));
    expect(cands, isNot(contains('Scalp Lotion')));
    expect(cands, isNot(contains('For men only')));
  });

  test('SemVer comparison works accurately for updates', () {
    expect(AppUpdateService.compareSemVer('1.1.0', '1.0.0'), greaterThan(0));
    expect(AppUpdateService.compareSemVer('v1.0.0', '1.0.0'), equals(0));
    expect(AppUpdateService.compareSemVer('1.0.0', '1.0.1'), lessThan(0));
  });

  test('Alternatives helpers extract active ingredients and fallback queries cleanly', () {
    expect(
      DrugApiService.extractActiveIngredients('caffeine+paracetamol(acetaminophen)'),
      ['caffeine', 'paracetamol'],
    );
    final noActiveDrug = Drug.fromJson({
      'id': 100,
      'name': 'noradrenaline 2mg/ml 50 amp (vitaris)',
      'arabic': 'نور ادرينالين 2مجم/مل 50 امبولة (فيتاريس)',
      'active': '',
      'company': 'vitaris',
      'price': '2360',
    });
    expect(DrugApiService.buildFallbackQueryForDrug(noActiveDrug), 'noradrenaline');
  });
}
