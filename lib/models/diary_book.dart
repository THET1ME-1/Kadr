// Справочники дневника просмотра: свои люди, свои места и свои эмоции.
// Живут в библиотеке под ключом `diary`, едут в копию и синхронизацию.
// Удаление — пометка `deleted`, чтобы второе устройство не вернуло запись.

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse('$v');

/// Человек, с которым смотрел. Не обязательно друг в Kadr: [friendId]
/// связывает его с другом, когда тот появится.
class DiaryPerson {
  final String id;
  String name;

  /// Номер цвета аватара в [kPersonColors].
  int color;

  /// Id друга в Kadr, если человек с ним связан.
  String? friendId;

  /// Друзья, про которых человек сказал «это другой человек»: Kadr больше
  /// не предлагает их связать.
  List<String> notFriends;
  DateTime? editedAt;
  bool deleted;

  DiaryPerson({
    required this.id,
    required this.name,
    this.color = 0,
    this.friendId,
    List<String>? notFriends,
    this.editedAt,
    this.deleted = false,
  }) : notFriends = notFriends ?? [];

  factory DiaryPerson.fromJson(Map<String, dynamic> j) => DiaryPerson(
    id: '${j['id']}',
    name: j['name'] as String? ?? '',
    color: (j['color'] as num?)?.toInt() ?? 0,
    friendId: j['friendId'] as String?,
    notFriends: [for (final f in (j['notFriends'] as List? ?? [])) '$f'],
    editedAt: _date(j['edited']),
    deleted: j['deleted'] == true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'color': color,
    if (friendId != null) 'friendId': friendId,
    if (notFriends.isNotEmpty) 'notFriends': notFriends,
    if (editedAt != null) 'edited': editedAt!.toIso8601String(),
    if (deleted) 'deleted': true,
  };
}

/// Своё место просмотра. Стандартные (дом, кино, в гостях, поездка) живут
/// в каталоге и сюда не пишутся.
class DiaryPlace {
  final String id;
  String name;

  /// Ключ значка из [kPlaceIcons].
  String icon;
  DateTime? editedAt;
  bool deleted;

  DiaryPlace({
    required this.id,
    required this.name,
    required this.icon,
    this.editedAt,
    this.deleted = false,
  });

  factory DiaryPlace.fromJson(Map<String, dynamic> j) => DiaryPlace(
    id: '${j['id']}',
    name: j['name'] as String? ?? '',
    icon: j['icon'] as String? ?? 'place',
    editedAt: _date(j['edited']),
    deleted: j['deleted'] == true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    if (editedAt != null) 'edited': editedAt!.toIso8601String(),
    if (deleted) 'deleted': true,
  };
}

/// Своя эмоция: эмодзи и слово. Эмодзи и есть её id: в дневнике эмоции
/// хранятся эмодзи, как и раньше.
class DiaryMood {
  final String emoji;
  String label;
  DateTime? editedAt;
  bool deleted;

  DiaryMood({
    required this.emoji,
    required this.label,
    this.editedAt,
    this.deleted = false,
  });

  factory DiaryMood.fromJson(Map<String, dynamic> j) => DiaryMood(
    emoji: '${j['emoji']}',
    label: j['label'] as String? ?? '',
    editedAt: _date(j['edited']),
    deleted: j['deleted'] == true,
  );

  Map<String, dynamic> toJson() => {
    'emoji': emoji,
    'label': label,
    if (editedAt != null) 'edited': editedAt!.toIso8601String(),
    if (deleted) 'deleted': true,
  };
}

/// Все три справочника вместе — так они лежат в файле библиотеки.
class DiaryBook {
  final List<DiaryPerson> people;
  final List<DiaryPlace> places;
  final List<DiaryMood> moods;

  DiaryBook({
    List<DiaryPerson>? people,
    List<DiaryPlace>? places,
    List<DiaryMood>? moods,
  }) : people = people ?? [],
       places = places ?? [],
       moods = moods ?? [];

  bool get isEmpty => people.isEmpty && places.isEmpty && moods.isEmpty;

  factory DiaryBook.fromJson(Map<String, dynamic>? j) {
    List<T> each<T>(String key, T Function(Map<String, dynamic>) make) => [
      for (final e in (j?[key] as List? ?? const []))
        if (e is Map) make(e.cast<String, dynamic>()),
    ];
    return DiaryBook(
      people: each('people', DiaryPerson.fromJson),
      places: each('places', DiaryPlace.fromJson),
      moods: each('moods', DiaryMood.fromJson),
    );
  }

  Map<String, dynamic> toJson() => {
    if (people.isNotEmpty) 'people': [for (final p in people) p.toJson()],
    if (places.isNotEmpty) 'places': [for (final p in places) p.toJson()],
    if (moods.isNotEmpty) 'moods': [for (final m in moods) m.toJson()],
  };

  /// Живые (не удалённые) записи.
  Iterable<DiaryPerson> get livePeople => people.where((p) => !p.deleted);
  Iterable<DiaryPlace> get livePlaces => places.where((p) => !p.deleted);
  Iterable<DiaryMood> get liveMoods => moods.where((m) => !m.deleted);

  DiaryPerson? person(String id) {
    for (final p in people) {
      if (p.id == id) return p;
    }
    return null;
  }

  DiaryPlace? place(String id) {
    for (final p in places) {
      if (p.id == id) return p;
    }
    return null;
  }

  DiaryMood? mood(String emoji) {
    for (final m in moods) {
      if (m.emoji == emoji) return m;
    }
    return null;
  }
}

/// Как часто что встречается в дневнике: по ним строка в окне просмотра
/// ставит частое первым, а экран людей пишет «N просмотров вместе».
class DiaryUsage {
  final Map<String, int> moods = {};
  final Map<String, int> people = {};
  final Map<String, int> places = {};

  /// Когда последний раз смотрел с человеком.
  final Map<String, DateTime> lastWith = {};
}

/// Id человека из имени: два устройства, перенёсшие одно и то же «с кем»,
/// получают одну запись, а не две.
String personIdFromName(String name) => 'n:${name.trim().toLowerCase()}';

/// Id человека, заведённого из друга в Kadr.
String personIdFromFriend(String friendId) => 'f:$friendId';

/// Имена из старого свободного поля «с кем»: «Федя, Мама и Саня» → три
/// имени. Предлог в начале («с Мариной») снимается, падеж остаётся: имя
/// человек поправит на экране людей.
List<String> splitWithWhom(String raw) {
  final out = <String>[];
  for (var part in raw.split(RegExp(r'\s*(?:,|;|\+|\s+и\s+|\s+and\s+)\s*'))) {
    part = part.trim().replaceFirst(
      RegExp(r'^(с|со|with)\s+', caseSensitive: false),
      '',
    );
    if (part.isNotEmpty &&
        !out.any((x) => x.toLowerCase() == part.toLowerCase())) {
      out.add(part);
    }
  }
  return out;
}

/// Более свежая из двух записей справочника: позднее правленая, а запись
/// без момента правки уступает правленой. При равенстве остаётся [a].
T newerEntry<T>(T a, T b, DateTime? Function(T) edited) {
  final ea = edited(a), eb = edited(b);
  if (ea == null) return eb == null ? a : b;
  if (eb == null) return a;
  return eb.isAfter(ea) ? b : a;
}
