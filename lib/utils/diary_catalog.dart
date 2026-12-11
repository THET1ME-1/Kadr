// Каталог дневника просмотра: эмоции по группам, стандартные места, значки
// своих мест и цвета людей. Подписи эмоций лежат здесь же на семи языках:
// это словарь одного экрана, и в общем словаре он только мешал бы.

import 'package:flutter/material.dart';

import '../l10n/locale_controller.dart';
import 'material_icon_catalog.dart';

export 'material_icon_catalog.dart';

/// Эмоция каталога: эмодзи (так она хранится в дневнике) и подписи по языкам.
class MoodDef {
  final String emoji;
  final Map<String, String> labels;
  const MoodDef(this.emoji, this.labels);

  String get label => _pick(labels);
}

/// Группа эмоций — вкладка на экране «Эмоции».
class MoodGroup {
  final String id;
  final Map<String, String> names;
  final List<MoodDef> moods;
  const MoodGroup(this.id, this.names, this.moods);

  String get name => _pick(names);
}

String _pick(Map<String, String> m) =>
    m[LocaleController.instance.code] ?? m['en'] ?? m['ru'] ?? '';

Map<String, String> _l(
  String ru,
  String en,
  String de,
  String fr,
  String es,
  String it,
  String pt,
) => {'ru': ru, 'en': en, 'de': de, 'fr': fr, 'es': es, 'it': it, 'pt': pt};

/// Все эмоции каталога. Двенадцать прежних эмодзи дневника и двенадцать
/// эмоций TV Time здесь есть: старые записи получают подписи.
final List<MoodGroup> kMoodGroups = [
  MoodGroup(
    'delight',
    _l(
      'Восторг',
      'Delight',
      'Begeisterung',
      'Enthousiasme',
      'Entusiasmo',
      'Entusiasmo',
      'Empolgação',
    ),
    [
      MoodDef(
        '🤩',
        _l(
          'Отлично',
          'Great',
          'Großartig',
          'Génial',
          'Genial',
          'Fantastico',
          'Ótimo',
        ),
      ),
      MoodDef(
        '🔥',
        _l('Эпично', 'Epic', 'Episch', 'Épique', 'Épico', 'Epico', 'Épico'),
      ),
      MoodDef(
        '👍',
        _l(
          'Понравилось',
          'Liked it',
          'Gefallen',
          'J’ai aimé',
          'Me gustó',
          'Mi è piaciuto',
          'Gostei',
        ),
      ),
      MoodDef(
        '😍',
        _l(
          'Влюбился',
          'In love',
          'Verliebt',
          'Coup de cœur',
          'Enamorado',
          'Innamorato',
          'Apaixonado',
        ),
      ),
      MoodDef(
        '😎',
        _l('Круто', 'Cool', 'Cool', 'Stylé', 'Guay', 'Figo', 'Massa'),
      ),
      MoodDef(
        '👑',
        _l(
          'Шедевр',
          'Masterpiece',
          'Meisterwerk',
          'Chef-d’œuvre',
          'Obra maestra',
          'Capolavoro',
          'Obra-prima',
        ),
      ),
    ],
  ),
  MoodGroup(
    'touched',
    _l('Тронуло', 'Moved', 'Berührt', 'Ému', 'Emoción', 'Emozione', 'Emoção'),
    [
      MoodDef(
        '🥹',
        _l(
          'Тронуло',
          'Touching',
          'Berührend',
          'Touchant',
          'Conmovedor',
          'Commovente',
          'Comovente',
        ),
      ),
      MoodDef(
        '😭',
        _l(
          'Плакал',
          'Cried',
          'Geweint',
          'J’ai pleuré',
          'Lloré',
          'Ho pianto',
          'Chorei',
        ),
      ),
      MoodDef(
        '🫶',
        _l(
          'Тепло',
          'Heartwarming',
          'Herzerwärmend',
          'Réconfortant',
          'Entrañable',
          'Dolce',
          'Acolhedor',
        ),
      ),
      MoodDef(
        '🥲',
        _l(
          'Ностальгия',
          'Nostalgic',
          'Nostalgisch',
          'Nostalgique',
          'Nostálgico',
          'Nostalgico',
          'Nostálgico',
        ),
      ),
      MoodDef(
        '✨',
        _l(
          'Красиво',
          'Beautiful',
          'Wunderschön',
          'Magnifique',
          'Precioso',
          'Bellissimo',
          'Lindo',
        ),
      ),
    ],
  ),
  MoodGroup(
    'laugh',
    _l('Смех', 'Laughs', 'Lachen', 'Rire', 'Risa', 'Risate', 'Risos'),
    [
      MoodDef(
        '😂',
        _l(
          'Смешно',
          'Funny',
          'Lustig',
          'Drôle',
          'Divertido',
          'Divertente',
          'Engraçado',
        ),
      ),
      MoodDef(
        '🤣',
        _l(
          'Уморительно',
          'Hilarious',
          'Urkomisch',
          'Hilarant',
          'Desternillante',
          'Esilarante',
          'Hilário',
        ),
      ),
      MoodDef(
        '🥰',
        _l('Мило', 'Cute', 'Süß', 'Mignon', 'Adorable', 'Carino', 'Fofo'),
      ),
      MoodDef(
        '😏',
        _l(
          'Иронично',
          'Ironic',
          'Ironisch',
          'Ironique',
          'Irónico',
          'Ironico',
          'Irônico',
        ),
      ),
    ],
  ),
  MoodGroup(
    'tension',
    _l(
      'Напряжение',
      'Tension',
      'Spannung',
      'Tension',
      'Tensión',
      'Tensione',
      'Tensão',
    ),
    [
      MoodDef(
        '😬',
        _l(
          'Напряжённо',
          'Tense',
          'Spannend',
          'Tendu',
          'Tenso',
          'Teso',
          'Tenso',
        ),
      ),
      MoodDef(
        '😰',
        _l(
          'Тревожно',
          'Anxious',
          'Beklemmend',
          'Angoissant',
          'Inquietante',
          'Ansioso',
          'Angustiante',
        ),
      ),
      MoodDef(
        '🫣',
        _l(
          'Нервы',
          'On edge',
          'Nervenkitzel',
          'Sur les nerfs',
          'De nervios',
          'Col fiato sospeso',
          'Nervoso',
        ),
      ),
      MoodDef(
        '💓',
        _l(
          'Не оторваться',
          'Gripping',
          'Fesselnd',
          'Captivant',
          'Atrapante',
          'Avvincente',
          'Viciante',
        ),
      ),
    ],
  ),
  MoodGroup(
    'fear',
    _l('Страх', 'Fear', 'Angst', 'Peur', 'Miedo', 'Paura', 'Medo'),
    [
      MoodDef(
        '😱',
        _l(
          'Страшно',
          'Scary',
          'Gruselig',
          'Effrayant',
          'Da miedo',
          'Spaventoso',
          'Assustador',
        ),
      ),
      MoodDef(
        '👻',
        _l(
          'Жутко',
          'Creepy',
          'Unheimlich',
          'Glauque',
          'Escalofriante',
          'Da brividi',
          'Sinistro',
        ),
      ),
      MoodDef(
        '🤢',
        _l(
          'Мерзко',
          'Gross',
          'Eklig',
          'Dégoûtant',
          'Asqueroso',
          'Disgustoso',
          'Nojento',
        ),
      ),
    ],
  ),
  MoodGroup(
    'surprise',
    _l(
      'Удивление',
      'Surprise',
      'Überraschung',
      'Surprise',
      'Sorpresa',
      'Sorpresa',
      'Surpresa',
    ),
    [
      MoodDef(
        '😮',
        _l(
          'Неожиданно',
          'Unexpected',
          'Unerwartet',
          'Inattendu',
          'Inesperado',
          'Inaspettato',
          'Inesperado',
        ),
      ),
      MoodDef(
        '🤯',
        _l(
          'Вынос мозга',
          'Mind-blowing',
          'Umwerfend',
          'Hallucinant',
          'Alucinante',
          'Sconvolgente',
          'Surpreendente',
        ),
      ),
      MoodDef(
        '🌀',
        _l(
          'Твист',
          'Plot twist',
          'Plot-Twist',
          'Retournement',
          'Giro',
          'Colpo di scena',
          'Reviravolta',
        ),
      ),
      MoodDef(
        '😳',
        _l(
          'Шок',
          'Shocking',
          'Schockierend',
          'Choquant',
          'Impactante',
          'Scioccante',
          'Chocante',
        ),
      ),
    ],
  ),
  MoodGroup(
    'thought',
    _l(
      'Мысли',
      'Thoughts',
      'Gedanken',
      'Réflexion',
      'Reflexión',
      'Riflessione',
      'Reflexão',
    ),
    [
      MoodDef(
        '🤔',
        _l(
          'Задумался',
          'Thought-provoking',
          'Nachdenklich',
          'Ça fait réfléchir',
          'Para pensar',
          'Fa riflettere',
          'Reflexivo',
        ),
      ),
      MoodDef(
        '🧠',
        _l(
          'Глубоко',
          'Deep',
          'Tiefgründig',
          'Profond',
          'Profundo',
          'Profondo',
          'Profundo',
        ),
      ),
      MoodDef(
        '🙃',
        _l(
          'Странно',
          'Weird',
          'Seltsam',
          'Bizarre',
          'Raro',
          'Strano',
          'Estranho',
        ),
      ),
      MoodDef(
        '😵‍💫',
        _l(
          'Запутанно',
          'Confusing',
          'Verwirrend',
          'Confus',
          'Confuso',
          'Confuso',
          'Confuso',
        ),
      ),
    ],
  ),
  MoodGroup(
    'heavy',
    _l('Тяжело', 'Heavy', 'Schwer', 'Lourd', 'Duro', 'Pesante', 'Pesado'),
    [
      MoodDef(
        '😢',
        _l('Грустно', 'Sad', 'Traurig', 'Triste', 'Triste', 'Triste', 'Triste'),
      ),
      MoodDef(
        '💔',
        _l(
          'Больно',
          'Heartbreaking',
          'Herzzerreißend',
          'Déchirant',
          'Desgarrador',
          'Straziante',
          'De partir o coração',
        ),
      ),
      MoodDef(
        '😶',
        _l(
          'Тяжело',
          'Heavy',
          'Bedrückend',
          'Pesant',
          'Duro',
          'Pesante',
          'Pesado',
        ),
      ),
      MoodDef(
        '😤',
        _l(
          'Злость',
          'Angry',
          'Wütend',
          'Énervant',
          'Indignante',
          'Irritante',
          'Revoltante',
        ),
      ),
    ],
  ),
  MoodGroup(
    'boring',
    _l(
      'Скука',
      'Boredom',
      'Langeweile',
      'Ennui',
      'Aburrimiento',
      'Noia',
      'Tédio',
    ),
    [
      MoodDef(
        '🥱',
        _l(
          'Скучно',
          'Boring',
          'Langweilig',
          'Ennuyeux',
          'Aburrido',
          'Noioso',
          'Chato',
        ),
      ),
      MoodDef(
        '🐌',
        _l(
          'Затянуто',
          'Dragged',
          'Langatmig',
          'Longuet',
          'Lento',
          'Lento',
          'Arrastado',
        ),
      ),
      MoodDef(
        '😴',
        _l(
          'Уснул',
          'Fell asleep',
          'Eingeschlafen',
          'Endormi',
          'Me dormí',
          'Mi sono addormentato',
          'Dormi',
        ),
      ),
      MoodDef(
        '😐',
        _l(
          'Так себе',
          'Meh',
          'Naja',
          'Bof',
          'Regular',
          'Così così',
          'Mais ou menos',
        ),
      ),
      MoodDef(
        '👎',
        _l(
          'Разочарование',
          'Disappointing',
          'Enttäuschend',
          'Décevant',
          'Decepcionante',
          'Deludente',
          'Decepcionante',
        ),
      ),
    ],
  ),
];

/// Эмоция каталога по эмодзи или null.
MoodDef? moodDef(String emoji) {
  final e = kMoodRenamed[emoji] ?? emoji;
  for (final g in kMoodGroups) {
    for (final m in g.moods) {
      if (m.emoji == e) return m;
    }
  }
  return null;
}

/// Эмодзи 0.33.0, заменённые на анимированные: записи с ними сохраняют
/// подпись своей эмоции.
const Map<String, String> kMoodRenamed = {'🕰️': '🥲', '🧩': '😵‍💫'};

/// Файл анимации Noto эмодзи [emoji] в `assets/emoji/` (код без FE0F).
/// Null — анимации нет: свои эмоции и неизвестные рисуются текстом.
String? moodAnimationAsset(String emoji) {
  final e = kMoodRenamed[emoji] ?? emoji;
  if (moodDef(e) == null) return null;
  final code = [
    for (final r in e.runes)
      if (r != 0xfe0f) r.toRadixString(16),
  ].join('_');
  return 'assets/emoji/$code.json';
}

/// Эмоции, с которых начинается строка в окне, пока своей истории нет.
const List<String> kStarterMoods = ['😂', '🔥', '🥹', '🤔', '😱', '😴'];

/// Стандартное место: код в дневнике, значок, ключ подписи.
class BuiltinPlace {
  final String code;
  final IconData icon;
  final String labelKey;
  const BuiltinPlace(this.code, this.icon, this.labelKey);
}

const List<BuiltinPlace> kBuiltinPlaces = [
  BuiltinPlace('home', Icons.home_rounded, 'diary_place_home'),
  BuiltinPlace('cinema', Icons.theaters_rounded, 'diary_place_cinema'),
  BuiltinPlace('guest', Icons.weekend_rounded, 'diary_place_guest'),
  BuiltinPlace('trip', Icons.luggage_rounded, 'diary_place_trip'),
];

/// Значки своих мест: ключ в файле → значок.
/// Значок своего места по ключу из файла: старые ключи первых версий
/// (`cinema`, `sofa`, `tv`, `car`…) или имя из [kMaterialIcons].
IconData placeIconOf(String? key) =>
    kPlaceIcons[key] ?? kMaterialIcons[key] ?? Icons.place_rounded;

/// Значки, которые строка выбора предлагает рядом с выбранным.
const List<String> kSuggestedPlaceIcons = [
  'home',
  'cottage',
  'theaters',
  'train',
  'flight',
  'weekend',
  'luggage',
];

/// Ключи первых версий. Метка первой: она стоит по умолчанию.
const Map<String, IconData> kPlaceIcons = {
  'place': Icons.place_rounded,
  'home': Icons.home_rounded,
  'cinema': Icons.theaters_rounded,
  'sofa': Icons.weekend_rounded,
  'luggage': Icons.luggage_rounded,
  'cottage': Icons.cottage_rounded,
  'person': Icons.person_rounded,
  'train': Icons.train_rounded,
  'flight': Icons.flight_rounded,
  'laptop': Icons.laptop_rounded,
  'tv': Icons.live_tv_rounded,
  'car': Icons.directions_car_rounded,
  'bed': Icons.bed_rounded,
  'school': Icons.school_rounded,
  'work': Icons.work_rounded,
};

/// Цвета аватара человека: фон и буква. Пастель с тёмной буквой читается
/// и в светлой, и в тёмной теме.
const List<(Color, Color)> kPersonColors = [
  (Color(0xFFCBE6FF), Color(0xFF184B6B)),
  (Color(0xFFFFD8E4), Color(0xFF633B48)),
  (Color(0xFFE8DEF8), Color(0xFF4A4458)),
  (Color(0xFFC4EED0), Color(0xFF0F5223)),
  (Color(0xFFFFDCC2), Color(0xFF6E3900)),
  (Color(0xFFFFF1A8), Color(0xFF5C4B00)),
];

/// Цвет человека по номеру; номер вне палитры заворачивается по кругу.
(Color, Color) personColors(int i) =>
    kPersonColors[i.abs() % kPersonColors.length];
