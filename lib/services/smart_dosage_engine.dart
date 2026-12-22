import '../models/drug.dart';
import '../models/medication.dart';

class SmartDosageRecommendation {
  const SmartDosageRecommendation({
    required this.frequencyPerDay,
    required this.doseAmount,
    required this.mealTiming,
    required this.mealDetail,
    required this.suggestedTimes,
    required this.explanation,
    required this.matchedPharmacologically,
    this.suggestedCourseDays,
  });

  final int frequencyPerDay;
  final String doseAmount;
  final MealTiming mealTiming;
  final String mealDetail;
  final List<String> suggestedTimes;
  final String explanation;
  final bool matchedPharmacologically;
  final int? suggestedCourseDays;

  String get frequencyLabel => SmartDosageEngine.frequencyLabel(frequencyPerDay);

  /// Compact dose line saved and displayed in notifications & lock-screen alarm
  String get formattedDoseLine =>
      SmartDosageEngine.composeDoseLine(doseAmount, mealTiming);
}

class _DosageRule {
  const _DosageRule({
    required this.keywords,
    required this.frequencyPerDay,
    required this.mealTiming,
    required this.mealDetail,
    required this.explanation,
    this.overrideTimes,
    this.courseDays,
    this.overrideDoseAmount,
  });

  final List<String> keywords;
  final int frequencyPerDay;
  final MealTiming mealTiming;
  final String mealDetail;
  final String explanation;
  final List<String>? overrideTimes;
  final int? courseDays;
  final String? overrideDoseAmount;
}

/// Intelligent Egyptian Medication Dosage Engine:
/// Analyzes active ingredient, dosage form (SR/XR, syrup, spray, drops, etc.),
/// and pharmacological class to automatically suggest daily frequency,
/// meal relation (before/after/with food, empty stomach, bedtime), alarm times,
/// and course duration — while remaining 100% editable by the user.
class SmartDosageEngine {
  SmartDosageEngine._();

  static const List<_DosageRule> _rules = [
    // 1. Thyroid hormones (strictly empty stomach)
    _DosageRule(
      keywords: ['levothyroxine', 'eltroxin', 'euthyrox'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.emptyStomach,
      mealDetail: 'على الريق قبل الإفطار بـ 30 إلى 60 دقيقة',
      overrideTimes: ['07:00'],
      explanation:
          'هرمون الغدة الدرقية يُمتص بأفضل كفاءة على معدة فارغة صباحاً قبل الإفطار بـ 30–60 دقيقة وبعيداً عن الحديد والكالسيوم.',
    ),

    // 2. PPIs (Omeprazole, Esomeprazole, Pantoprazole, etc.)
    _DosageRule(
      keywords: [
        'omeprazole',
        'esomeprazole',
        'pantoprazole',
        'lansoprazole',
        'rabeprazole',
        'dexlansoprazole',
        'controloc',
        'nexium',
        'omez',
        'dawn',
      ],
      frequencyPerDay: 1,
      mealTiming: MealTiming.beforeFood,
      mealDetail: 'قبل وجبة الإفطار بـ 30 إلى 60 دقيقة',
      overrideTimes: ['07:30'],
      explanation:
          'مثبط لحموضة المعدة (PPI): يُؤخذ عادةً مرة يومياً قبل الإفطار بـ 30–60 دقيقة لتحقيق أقوى حماية للمعدة طوال اليوم.',
    ),

    // 3. Prokinetics & Anti-emetics (before meals)
    _DosageRule(
      keywords: [
        'domperidone',
        'motilium',
        'mosapride',
        'itopride',
        'metoclopramide',
        'mebeverine',
        'colona',
        'coloverin',
        'duspatalin',
        'trimebutine',
        'gast-reg',
      ],
      frequencyPerDay: 3,
      mealTiming: MealTiming.beforeFood,
      mealDetail: 'قبل الأكل بـ 15 إلى 30 دقيقة',
      overrideTimes: ['08:00', '14:30', '20:30'],
      explanation:
          'منظم لحركة المعدة والقولون: يُؤخذ عادةً 3 مرات يومياً قبل الوجبات بـ 15–30 دقيقة لتخفيف التقلصات والانتفاخ.',
    ),

    // 4. Anti-edema enzymes (Alphintern / Trypsin / Chymotrypsin)
    _DosageRule(
      keywords: [
        'trypsin',
        'chymotrypsin',
        'alphachymotrypsin',
        'alphintern',
        'serratiopeptidase',
        'ambizim',
        'newbezim',
      ],
      frequencyPerDay: 3,
      mealTiming: MealTiming.beforeFood,
      mealDetail: 'قبل الأكل بساعة (أو بعده بساعتين) بدون مضغ',
      overrideTimes: ['07:30', '13:30', '19:30'],
      courseDays: 7,
      explanation:
          'مضاد للتورم والالتهاب: يُؤخذ عادةً 3 مرات يومياً قبل الأكل بساعة على معدة فارغة لضمان أفضل امتصاص.',
    ),

    // 5. Azithromycin (once daily 3-5 days)
    _DosageRule(
      keywords: ['azithromycin', 'zithromax', 'xithrone', 'zithrokan', 'azrolid'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.anytime,
      mealDetail: 'مرة واحدة يومياً في نفس الميعاد (يفضل بعد الأكل للأقراص)',
      overrideTimes: ['14:00'],
      courseDays: 3,
      explanation:
          'مضاد حيوي (أزيثروميسين): يُؤخذ جرعة واحدة فقط يومياً في نفس الموعد لمدة 3 إلى 5 أيام حسب وصف الطبيب.',
    ),

    // 6. Clarithromycin
    _DosageRule(
      keywords: ['clarithromycin', 'klacid', 'klarimix'],
      frequencyPerDay: 2,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'كل 12 ساعة (يفضل بعد الأكل)',
      overrideTimes: ['09:00', '21:00'],
      courseDays: 7,
      explanation:
          'مضاد حيوي (كلاريثروميسين): يُؤخذ مرتين يومياً كل 12 ساعة ويجب إكمال الكورس كاملاً.',
    ),

    // 7. Amoxicillin + Clavulanic (Augmentin / Hibiotic / Megamox / Curam)
    _DosageRule(
      keywords: [
        'clavulanic',
        'augmentin',
        'hibiotic',
        'megamox',
        'curam',
        'klavox',
        'amoclan',
      ],
      frequencyPerDay: 2,
      mealTiming: MealTiming.withFood,
      mealDetail: 'في بداية الوجبة كل 12 ساعة لتقليل اضطراب المعدة',
      overrideTimes: ['09:00', '21:00'],
      courseDays: 7,
      explanation:
          'مضاد حيوي واسع المجال (أموكسيسيللين + كلافولانيك): يُؤخذ عادةً كل 12 ساعة (للتركيز 1 جم) أو كل 8 ساعات في بداية الأكل.',
    ),

    // 8. Amoxicillin / Ampicillin / Sulbactam
    _DosageRule(
      keywords: ['amoxicillin', 'ampicillin', 'sulbactam', 'unasyn', 'flumox', 'emox'],
      frequencyPerDay: 3,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'كل 8 ساعات بانتظام (يفضل بعد الأكل)',
      overrideTimes: ['08:00', '16:00', '00:00'],
      courseDays: 7,
      explanation:
          'مضاد حيوي من مجموعة البنسلين: يُؤخذ عادةً كل 8 ساعات بانتظام مع إكمال المدة الموصوفة كاملة.',
    ),

    // 9. Levofloxacin / Moxifloxacin (once daily)
    _DosageRule(
      keywords: ['levofloxacin', 'moxifloxacin', 'tavanic', 'tavacin', 'avelox', 'lee-flox'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.anytime,
      mealDetail: 'مرة يومياً مع كوب ماء كبير (يفصل ساعتين عن الألبان والكالسيوم)',
      overrideTimes: ['10:00'],
      courseDays: 7,
      explanation:
          'مضاد حيوي (فلوروكينولون): يُؤخذ مرة واحدة يومياً مع شرب ماء وفير والفصل بساعتين عن منتجات الألبان والحديد.',
    ),

    // 10. Ciprofloxacin / Ofloxacin (twice daily)
    _DosageRule(
      keywords: ['ciprofloxacin', 'ofloxacin', 'ciprobay', 'ciprofar', 'serviflox'],
      frequencyPerDay: 2,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'كل 12 ساعة مع ماء وفير (يفصل ساعتين عن الألبان والكالسيوم)',
      overrideTimes: ['09:00', '21:00'],
      courseDays: 7,
      explanation:
          'مضاد حيوي: يُؤخذ مرتين يومياً كل 12 ساعة، وتجنب تناوله مباشرة مع اللبن أو مكملات الكالسيوم والحديد.',
    ),

    // 11. Cephalosporins (Cefixime once daily; Cefuroxime/Cefadroxil/Cefdinir twice daily)
    _DosageRule(
      keywords: ['cefixime', 'suprax', 'ximecef'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'مرة يومياً في نفس الميعاد (أو مقسمة مرتين حسب الجرعة)',
      overrideTimes: ['10:00'],
      courseDays: 7,
      explanation:
          'مضاد حيوي (سيفيكسيم): يُؤخذ عادةً مرة واحدة يومياً كل 24 ساعة مع الالتزام بإكمال الكورس.',
    ),
    _DosageRule(
      keywords: ['cefuroxime', 'cefadroxil', 'cefdinir', 'cephalexin', 'zinnat', 'duricef', 'curisafe', 'keflex'],
      frequencyPerDay: 2,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'مرتين يومياً كل 12 ساعة بعد الأكل',
      overrideTimes: ['09:00', '21:00'],
      courseDays: 7,
      explanation:
          'مضاد حيوي من مجموعة السيفالوسبورين: يُؤخذ عادةً مرتين يومياً كل 12 ساعة بعد الأكل لتحسين الامتصاص.',
    ),

    // 12. Metronidazole / Nitazoxanide / Antinal / Intestinal antiseptics
    _DosageRule(
      keywords: ['metronidazole', 'flagyl', 'amrizole', 'tinidazole'],
      frequencyPerDay: 3,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'بعد الأكل كل 8 ساعات لتقليل تهيج المعدة',
      overrideTimes: ['08:30', '15:30', '22:30'],
      courseDays: 7,
      explanation:
          'مضاد للطفيليات والبكتيريا اللاهوائية: يُؤخذ عادةً 3 مرات يومياً بعد الأكل لمدة 5–7 أيام.',
    ),
    _DosageRule(
      keywords: ['nitazoxanide', 'nanazoxid', 'cryptonaz'],
      frequencyPerDay: 2,
      mealTiming: MealTiming.withFood,
      mealDetail: 'كل 12 ساعة مع الأكل لمدة 3 أيام',
      overrideTimes: ['09:00', '21:00'],
      courseDays: 3,
      explanation:
          'مطهر معوي ومضاد للطفيليات: يُؤخذ مرتين يومياً كل 12 ساعة مع الطعام لمدة 3 أيام.',
    ),
    _DosageRule(
      keywords: ['nifuroxazide', 'antinal', 'diax', 'streptoquin', 'kapect', 'diosmectite'],
      frequencyPerDay: 4,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'كل 6 ساعات مع الإكثار من السوائل',
      overrideTimes: ['08:00', '14:00', '20:00', '02:00'],
      courseDays: 5,
      explanation:
          'مطهر معوي ومضاد للإسهال: يُؤخذ عادةً 3 إلى 4 مرات يومياً (كل 6–8 ساعات) مع شرب سوائل كافية.',
    ),

    // 13. Diclofenac / NSAIDs (strictly AFTER FOOD!)
    _DosageRule(
      keywords: [
        'diclofenac',
        'cataflam',
        'voltaren',
        'catafast',
        'declophen',
        'olfen',
        'ibuprofen',
        'brufen',
        'ketoprofen',
        'ketofan',
        'bi-alcofan',
        'naproxen',
        'ketorolac',
        'ketolac',
      ],
      frequencyPerDay: 2,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'بعد الأكل مباشرة مع كوب ماء لحماية المعدة',
      overrideTimes: ['09:30', '21:30'],
      courseDays: 5,
      explanation:
          'مسكن ومضاد للالتهاب (NSAID): يُؤخذ دائماً بعد الأكل لحماية جدار المعدة، مرتين إلى 3 مرات يومياً عند اللزوم.',
    ),

    // 14. Once-daily NSAIDs (Meloxicam, Celecoxib, Etoricoxib, Piroxicam)
    _DosageRule(
      keywords: ['meloxicam', 'mobic', 'antiflam', 'celecoxib', 'celebrex', 'etoricoxib', 'arcoxia', 'piroxicam', 'feldene'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'مرة واحدة يومياً بعد الأكل',
      overrideTimes: ['15:00'],
      courseDays: 7,
      explanation:
          'مضاد التهاب ممتد المفعول: يُؤخذ عادةً مرة واحدة يومياً بعد الوجبة الرئيسية لحماية المعدة.',
    ),

    // 15. Paracetamol (Panadol / Abimol / Paramol / Cetal)
    _DosageRule(
      keywords: ['paracetamol', 'acetaminophen', 'panadol', 'abimol', 'paramol', 'cetal', 'adol', 'pyral'],
      frequencyPerDay: 3,
      mealTiming: MealTiming.anytime,
      mealDetail: 'كل 6 إلى 8 ساعات عند اللزوم (مع أو بدون طعام)',
      overrideTimes: ['08:00', '16:00', '00:00'],
      explanation:
          'مسكن وخافض للحرارة (باراسيتامول): يُؤخذ كل 6–8 ساعات عند اللزوم بحد أقصى 4 جم يومياً، ويمكن تناوله قبل أو بعد الأكل.',
    ),

    // 16. Cold & Flu Combinations (Congestal / Comtrex / 123 / Flurest / Power Caps)
    _DosageRule(
      keywords: [
        'chlorpheniramine',
        'pseudoephedrine',
        'phenylephrine',
        'congestal',
        'comtrex',
        'flurest',
        'power caps',
        'panadol cold',
        'one two three',
        '123',
        'night and day',
      ],
      frequencyPerDay: 3,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'كل 8 ساعات بعد الأكل (قد يسبب نعاساً)',
      overrideTimes: ['08:30', '15:30', '22:30'],
      courseDays: 5,
      explanation:
          'علاج لأعراض البرد والإنفلونزا: يُؤخذ عادةً 3 مرات يومياً بعد الأكل لمدة 3–5 أيام.',
    ),

    // 17. Cough syrups & mucolytics
    _DosageRule(
      keywords: ['ambroxol', 'bromhexine', 'acetylcysteine', 'carbocisteine', 'dextromethorphan', 'ivy', 'tusskan', 'mucosol', 'bronchicum', 'all-vent', 'selgon'],
      frequencyPerDay: 3,
      mealTiming: MealTiming.afterFood,
      mealDetail: '3 مرات يومياً بعد الأكل مع شرب ماء دافئ',
      overrideTimes: ['08:30', '15:00', '21:30'],
      courseDays: 7,
      explanation:
          'مذيب للبلغم أو مهدئ للكحة: يُؤخذ عادةً 3 مرات يومياً بعد الأكل مع الإكثار من السوائل الدافئة.',
    ),

    // 18. Nasal decongestant sprays (Otrivin / Afrin)
    _DosageRule(
      keywords: ['xylometazoline', 'oxymetazoline', 'otrivin', 'afrin', 'balkis'],
      frequencyPerDay: 2,
      mealTiming: MealTiming.anytime,
      mealDetail: 'بخة في كل فتحة أنف صباحاً ومساءً (بحد أقصى 5 أيام)',
      overrideTimes: ['09:00', '21:00'],
      courseDays: 5,
      overrideDoseAmount: 'بخة في كل فتحة أنف',
      explanation:
          'مزيل موضعي لاحتقان الأنف: يُستخدم مرتين إلى 3 مرات يومياً لمدة لا تزيد عن 5 أيام متواصلة لتجنب الاحتقان الارتدادي.',
    ),

    // 19. Beta blockers & Blood pressure (Once daily morning)
    _DosageRule(
      keywords: [
        'bisoprolol',
        'concor',
        'biso',
        'atenolol',
        'nebivolol',
        'nebilet',
        'amlodipine',
        'norvasc',
        'alkapress',
        'valsartan',
        'tareg',
        'exforge',
        'losartan',
        'telmisartan',
        'micardis',
        'olmesartan',
        'ramipril',
        'tritace',
        'lisinopril',
        'perindopril',
        'coversyl',
        'indapamide',
        'natrilix',
      ],
      frequencyPerDay: 1,
      mealTiming: MealTiming.anytime,
      mealDetail: 'مرة يومياً صباحاً في نفس الموعد (لا توقفه فجأة)',
      overrideTimes: ['09:00'],
      explanation:
          'دواء للضغط والقلب: يُؤخذ بانتظام مرة واحدة يومياً في نفس التوقيت صباحاً مع الطعام أو بدونه، ولا يُوقف بدون استشارة الطبيب.',
    ),

    // 20. Carvedilol / Captopril / Twice-daily cardio
    _DosageRule(
      keywords: ['carvedilol', 'dilatrol', 'captopril', 'capoten', 'propranolol', 'inderal'],
      frequencyPerDay: 2,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'مرتين يومياً كل 12 ساعة بانتظام',
      overrideTimes: ['09:00', '21:00'],
      explanation:
          'دواء لتنظيم الضغط أو ضربات القلب: يُؤخذ عادةً مرتين يومياً في موعد ثابت حسب وصف الطبيب.',
    ),

    // 21. Blood thinners (Aspirin / Clopidogrel / Rivaroxaban)
    _DosageRule(
      keywords: ['aspirin', 'aspocid', 'jusprin', 'clopidogrel', 'plavix', 'plavigrel', 'rivaroxaban', 'xarelto', 'rivarospire'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'مرة واحدة يومياً بعد الأكل (يفضل بعد الغداء)',
      overrideTimes: ['15:00'],
      explanation:
          'مضاد للجلطات وسيولة الدم: يُؤخذ مرة واحدة يومياً بانتظام بعد الأكل لتقليل تهيج المعدة.',
    ),
    _DosageRule(
      keywords: ['apixaban', 'eliquis', 'artixiban'],
      frequencyPerDay: 2,
      mealTiming: MealTiming.anytime,
      mealDetail: 'مرتين يومياً كل 12 ساعة بدقة',
      overrideTimes: ['09:00', '21:00'],
      explanation:
          'مضاد للتجلط (أبيكسابان): يُؤخذ مرتين يومياً كل 12 ساعة في نفس الموعد تماماً مع الطعام أو بدونه.',
    ),

    // 22. Statins / Cholesterol (Bedtime)
    _DosageRule(
      keywords: ['atorvastatin', 'lipitor', 'ator', 'rosuvastatin', 'crestor', 'rosuvador', 'simvastatin', 'zocor', 'pravastatin'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.bedtime,
      mealDetail: 'قرص واحد مساءً أو قبل النوم (مع أو بدون طعام)',
      overrideTimes: ['22:00'],
      explanation:
          'خافض للكوليسترول (ستاتين): يُفضل تناوله مرة واحدة مساءً قبل النوم لأن تصنيع الكوليسترول يبلغ ذروته ليلاً.',
    ),

    // 23. Diabetes — Metformin (After food)
    _DosageRule(
      keywords: ['metformin', 'cidophage', 'glucophage', 'amophage'],
      frequencyPerDay: 2,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'بعد الأكل مباشرة لتقليل اضطراب المعدة',
      overrideTimes: ['09:00', '21:00'],
      explanation:
          'منظم لسكر الدم (ميتفورمين): يُؤخذ بعد الوجبات مباشرة لتفادي الغثيان أو اضطراب المعدة.',
    ),

    // 24. Diabetes — Glimepiride / Gliclazide (Before breakfast!)
    _DosageRule(
      keywords: ['glimepiride', 'amaryl', 'dolcyl', 'glimaryl', 'gliclazide', 'diamicron'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.beforeFood,
      mealDetail: 'قبل وجبة الإفطار مباشرة (أو مع أول لقمة)',
      overrideTimes: ['08:00'],
      explanation:
          'خافض للسكر: يُؤخذ عادةً مرة يومياً قبل الإفطار مباشرة، واحرص على تناول وجبتك فوراً لتجنب هبوط السكر.',
    ),

    // 25. Diabetes — SGLT2 / DPP4 once daily
    _DosageRule(
      keywords: ['empagliflozin', 'jardiance', 'mellito', 'dapagliflozin', 'forxiga', 'sitagliptin', 'januvia', 'vildagliptin', 'galvus'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.anytime,
      mealDetail: 'مرة يومياً في الصباح مع الطعام أو بدونه',
      overrideTimes: ['09:00'],
      explanation:
          'منظم لسكر الدم: يُؤخذ عادةً مرة واحدة يومياً في موعد ثابت صباحاً.',
    ),

    // 26. Antihistamines & Montelukast (Bedtime)
    _DosageRule(
      keywords: [
        'cetirizine',
        'zyrtec',
        'levocetirizine',
        'levocet',
        'loratadine',
        'claritine',
        'desloratadine',
        'aerius',
        'fexofenadine',
        'telfast',
        'fastel',
        'bilastine',
        'montelukast',
        'singulair',
        'sedokast',
        'clear air',
      ],
      frequencyPerDay: 1,
      mealTiming: MealTiming.bedtime,
      mealDetail: 'مرة واحدة مساءً قبل النوم',
      overrideTimes: ['22:00'],
      explanation:
          'مضاد حساسية أو موسع وقائي للشعب: يُؤخذ عادةً مرة واحدة يومياً في المساء قبل النوم.',
    ),

    // 27. Corticosteroids (Morning after breakfast!)
    _DosageRule(
      keywords: ['prednisolone', 'solupred', 'hostacortin', 'dexamethasone', 'methylprednisolone', 'solu-medrol', 'betamethasone'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'صباحاً بعد الإفطار لتقليل الأرق وحماية المعدة',
      overrideTimes: ['09:00'],
      explanation:
          'كورتيكوستيرويد: يُؤخذ عادةً بعد الإفطار صباحاً لتقليل تهيج المعدة وتجنب الأرق، ولا يُوقف فجأة إذا طالت المدة.',
    ),

    // 28. Muscle relaxants
    _DosageRule(
      keywords: ['tizanidine', 'sirdalud', 'orphenadrine', 'norflex', 'baclofen', 'mylobac', 'dimra', 'myolgin', 'mark fast', 'relax'],
      frequencyPerDay: 3,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'بعد الأكل (قد يسبب نعاساً خفيفاً)',
      overrideTimes: ['08:30', '15:30', '22:30'],
      courseDays: 7,
      explanation:
          'باسط للعضلات: يُؤخذ عادةً مرتين إلى 3 مرات يومياً بعد الأكل.',
    ),

    // 29. Vitamins, Omega-3, Iron, Calcium, Zinc, Magnesium
    _DosageRule(
      keywords: ['cholecalciferol', 'vitamin d', 'vidrop', 'ossof', 'davil', 'omega', 'limitless omega', 'centrum', 'kerovit', 'vitamax', 'royal vit'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.withFood,
      mealDetail: 'مرة يومياً مع الوجبة الرئيسية (الغداء) لأفضل امتصاص',
      overrideTimes: ['15:00'],
      explanation:
          'فيتامينات ذائبة في الدهون / مكمل غذائي: يُؤخذ مرة يومياً مع وجبة الغداء لضمان أعلى امتصاص.',
    ),
    _DosageRule(
      keywords: ['iron', 'ferrous', 'feroglobin', 'ferrotron', 'pravotin', 'lactoferrin', 'haema'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'بعد الأكل (ويُفصل ساعتين عن الشاي والقهوة والألبان)',
      overrideTimes: ['15:00'],
      explanation:
          'مكمل حديد: يُؤخذ مرة يومياً (ويُفضل فصله ساعتين عن الشاي والقهوة ومنتجات الألبان لتعزيز امتصاصه).',
    ),
    _DosageRule(
      keywords: ['calcium', 'osteocare', 'calcimate', 'zinc', 'octozinc', 'magnesium', 'neuroton', 'milga', 'vitamin b', 'cyanocobalamin', 'folic', 'vitamin c', 'vitacid'],
      frequencyPerDay: 1,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'مرة يومياً بعد الأكل',
      overrideTimes: ['15:00'],
      explanation:
          'فيتامينات ومعادن داعمة للأعصاب والعظام والمناعة: تُؤخذ عادةً مرة واحدة يومياً بعد وجبة رئيسية.',
    ),
  ];

  static String frequencyLabel(int freq) {
    switch (freq) {
      case 1:
        return 'مرة واحدة يومياً';
      case 2:
        return 'مرتين يومياً (كل 12 ساعة)';
      case 3:
        return '3 مرات يومياً (كل 8 ساعات)';
      case 4:
        return '4 مرات يومياً (كل 6 ساعات)';
      default:
        return '$freq مرات يومياً';
    }
  }

  static List<String> defaultTimesForFrequency(int freq, MealTiming timing) {
    switch (freq) {
      case 1:
        switch (timing) {
          case MealTiming.emptyStomach:
            return ['07:00'];
          case MealTiming.beforeFood:
            return ['07:30'];
          case MealTiming.bedtime:
            return ['22:00'];
          case MealTiming.withFood:
            return ['15:00'];
          case MealTiming.afterFood:
            return ['09:30'];
          case MealTiming.anytime:
            return ['09:00'];
        }
      case 2:
        if (timing == MealTiming.beforeFood || timing == MealTiming.emptyStomach) {
          return ['08:00', '20:00'];
        }
        return ['09:00', '21:00'];
      case 3:
        if (timing == MealTiming.beforeFood) {
          return ['08:00', '14:30', '20:30'];
        }
        if (timing == MealTiming.afterFood || timing == MealTiming.withFood) {
          return ['08:30', '15:30', '22:00'];
        }
        return ['08:00', '16:00', '00:00'];
      case 4:
        return ['08:00', '14:00', '20:00', '02:00'];
      default:
        return ['09:00'];
    }
  }

  static String composeDoseLine(String doseAmount, MealTiming timing) {
    final clean = doseAmount.trim();
    if (clean.isEmpty) return timing.label;
    if (timing == MealTiming.anytime) return clean;
    if (clean.contains(timing.label)) return clean;
    return '$clean • ${timing.label}';
  }

  static String detectDoseAmountFromForm(Drug drug) {
    final combined = '${drug.name} ${drug.arabic}'.toLowerCase();
    if (combined.contains('syrup') ||
        combined.contains('susp') ||
        combined.contains('شراب') ||
        combined.contains('معلق')) {
      return '5 مل (ملعقة صغيرة)';
    }
    if (combined.contains('sachet') ||
        combined.contains('eff') ||
        combined.contains('فوار') ||
        combined.contains('أكياس') ||
        combined.contains('كيس')) {
      return 'كيس / قرص فوار في نصف كوب ماء';
    }
    if (combined.contains('nasal') ||
        combined.contains('spray') ||
        combined.contains('بخاخ')) {
      return 'بخة في كل فتحة أنف';
    }
    if (combined.contains('inhaler') || combined.contains('diskus')) {
      return 'بخة استنشاق';
    }
    if (combined.contains('eye drop') || combined.contains('قطرة عين')) {
      return 'نقطة في كل عين';
    }
    if (combined.contains('drop') || combined.contains('قطرة') || combined.contains('نقط')) {
      return 'نقطتان حسب الإرشاد';
    }
    if (combined.contains('cream') ||
        combined.contains('gel') ||
        combined.contains('oint') ||
        combined.contains('كريم') ||
        combined.contains('جل') ||
        combined.contains('مرهم')) {
      return 'طبقة رقيقة موضعياً';
    }
    if (combined.contains('supp') || combined.contains('لبوس') || combined.contains('أقماع')) {
      return 'قمع (لبوس) واحد';
    }
    if (combined.contains('amp') ||
        combined.contains('vial') ||
        combined.contains('inj') ||
        combined.contains('حقن') ||
        combined.contains('أمبول')) {
      return 'حقنة واحدة (تحت إشراف طبي)';
    }
    if (combined.contains('cap') || combined.contains('كبسول')) {
      return 'كبسولة واحدة';
    }
    return 'قرص واحد';
  }

  static bool _isExtendedRelease(Drug drug) {
    final n = ' ${drug.name.toLowerCase()} ';
    return n.contains(' sr ') ||
        n.contains(' xr ') ||
        n.contains(' mr ') ||
        n.contains(' cr ') ||
        n.contains(' er ') ||
        n.contains(' retard') ||
        n.contains(' extended') ||
        n.contains(' sustained') ||
        drug.arabic.contains('ممتد المفعول');
  }

  /// Main entry point: analyzes any Egyptian [Drug] and produces an intelligent,
  /// fully editable dosage schedule!
  static SmartDosageRecommendation analyze(Drug drug) {
    final combined =
        '${drug.active} ${drug.name} ${drug.arabic} ${drug.description} ${drug.uses}'
            .toLowerCase();
    final detectedAmount = detectDoseAmountFromForm(drug);
    final isExtended = _isExtendedRelease(drug);

    for (final rule in _rules) {
      if (rule.keywords.any((k) => combined.contains(k))) {
        var freq = rule.frequencyPerDay;
        var mealDetail = rule.mealDetail;
        var explanation = rule.explanation;

        // Extended-release / SR / XR / Retard tablets are typically once daily
        if (isExtended && freq > 1) {
          freq = 1;
          mealDetail = '${rule.mealTiming.label} (قرص ممتد المفعول — لا يُكسر أو يُمضغ)';
          explanation =
              'تركيز ممتد المفعول (SR/XR): يُؤخذ عادةً مرة واحدة يومياً دون كسر أو مضغ القرص. $explanation';
        }

        // Check if Augmentin/Amox-Clav is lower strength (e.g. 375 or 625 -> 3x daily)
        if (rule.keywords.contains('clavulanic') &&
            (combined.contains('625') || combined.contains('375'))) {
          freq = 3;
          mealDetail = 'في بداية الوجبة كل 8 ساعات لتقليل اضطراب المعدة';
        }

        final times = (freq == rule.frequencyPerDay && rule.overrideTimes != null)
            ? List<String>.from(rule.overrideTimes!)
            : defaultTimesForFrequency(freq, rule.mealTiming);

        return SmartDosageRecommendation(
          frequencyPerDay: freq,
          doseAmount: rule.overrideDoseAmount ?? detectedAmount,
          mealTiming: rule.mealTiming,
          mealDetail: mealDetail,
          suggestedTimes: times,
          explanation: explanation,
          matchedPharmacologically: true,
          suggestedCourseDays: rule.courseDays,
        );
      }
    }

    // Smart fallback based on dosage form, Arabic uses, and release type
    if (isExtended) {
      return SmartDosageRecommendation(
        frequencyPerDay: 1,
        doseAmount: detectedAmount,
        mealTiming: MealTiming.afterFood,
        mealDetail: 'مرة واحدة يومياً بعد الأكل (ممتد المفعول — لا يُمضغ)',
        suggestedTimes: ['09:30'],
        explanation:
            'مستحضر ممتد المفعول: يُؤخذ عادةً مرة واحدة يومياً في نفس الميعاد. يمكنك تعديل عدد المرات والأوقات حسب وصفة الطبيب.',
        matchedPharmacologically: false,
      );
    }

    if (combined.contains('cream') ||
        combined.contains('gel') ||
        combined.contains('oint') ||
        combined.contains('كريم') ||
        combined.contains('مرهم')) {
      return SmartDosageRecommendation(
        frequencyPerDay: 2,
        doseAmount: detectedAmount,
        mealTiming: MealTiming.anytime,
        mealDetail: 'دهان موضعي صباحاً ومساءً على منطقة نظيفة',
        suggestedTimes: ['09:00', '21:00'],
        explanation:
            'مستحضر موضعي للاستعمال الظاهري: يُستخدم عادةً مرتين يومياً صباحاً ومساءً، ويمكنك تعديل المواعيد يدوياً.',
        matchedPharmacologically: false,
      );
    }

    if (combined.contains('antibiotic') || combined.contains('مضاد حيوي')) {
      return SmartDosageRecommendation(
        frequencyPerDay: 2,
        doseAmount: detectedAmount,
        mealTiming: MealTiming.afterFood,
        mealDetail: 'كل 12 ساعة بانتظام بعد الأكل',
        suggestedTimes: ['09:00', '21:00'],
        suggestedCourseDays: 7,
        explanation:
            'مضاد حيوي: يُؤخذ بمواعيد منتظمة كل 12 ساعة (أو كل 8 ساعات حسب وصفة الطبيب) مع إكمال مدة العلاج.',
        matchedPharmacologically: false,
      );
    }

    // General default: twice daily after food (safe, common baseline — user can tap 1/2/3/4 anytime)
    return SmartDosageRecommendation(
      frequencyPerDay: 2,
      doseAmount: detectedAmount,
      mealTiming: MealTiming.afterFood,
      mealDetail: 'مرتين يومياً بعد الأكل (عدّلها حسب وصفة طبيبك)',
      suggestedTimes: ['09:00', '21:00'],
      explanation:
          'جدول مقترح تلقائياً بناءً على شكل الدواء ($detectedAmount). يمكنك تخصيص عدد المرات يومياً وعلاقته بالأكل وأوقات المنبه بسهولة أدناه.',
      matchedPharmacologically: false,
    );
  }
}
