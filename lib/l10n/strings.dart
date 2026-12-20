import 'locale_controller.dart';
import 'translations.dart';

/// Перевод строки по ключу на текущий язык.
///
/// Базовые ru/en лежат в [_strings]; остальные языки — в [kTranslations]
/// (translations.dart). Если перевода на выбранный язык нет — откатываемся на
/// английский, затем на русский, затем на сам ключ.
String tr(String key) {
  final code = LocaleController.instance.code;
  final extra = kTranslations[code]?[key];
  if (extra != null && extra.isNotEmpty) return extra;
  final entry = _strings[key];
  if (entry == null) return key;
  return entry[code] ?? entry['en'] ?? entry['ru'] ?? key;
}

/// Перевод с подстановкой `{name}` → значение.
String trf(String key, Map<String, Object> params) {
  var s = tr(key);
  params.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
  return s;
}

/// Число со словом в нужной форме: `trn('ss_days', 5)` → «5 дней».
///
/// Берёт ключ `<key>_one`, `<key>_few` или `<key>_many` и подставляет `{n}`
/// плюс [params]. Три формы нужны русскому; в языках, где их две, `_few`
/// и `_many` совпадают.
String trn(String key, int n, [Map<String, Object> params = const {}]) {
  final form = _pluralForm(LocaleController.instance.code, n);
  return trf('${key}_$form', {...params, 'n': n});
}

String _pluralForm(String code, int n) {
  final a = n.abs();
  switch (code) {
    case 'ru':
      if (a % 10 == 1 && a % 100 != 11) return 'one';
      final d = a % 10;
      if (d >= 2 && d <= 4 && (a % 100 < 12 || a % 100 > 14)) return 'few';
      return 'many';
    case 'fr':
      return a <= 1 ? 'one' : 'many';
    default:
      return a == 1 ? 'one' : 'many';
  }
}

/// Словарь интерфейсных строк (ru/en). Растёт по мере локализации экранов.
const Map<String, Map<String, String>> _strings = {
  // ------------------------------ Общее ------------------------------
  'app_name': {'ru': 'Kadr', 'en': 'Kadr'},
  'cancel': {'ru': 'Отмена', 'en': 'Cancel'},
  'poster_change': {'ru': 'Изменить постер', 'en': 'Change poster'},
  'poster_load_failed': {
    'ru': 'Не удалось загрузить постер',
    'en': 'Failed to load poster',
  },
  'poster_reset': {'ru': 'Вернуть оригинал', 'en': 'Restore original'},
  'disc_hide_section': {'ru': 'Скрывать в «Обзоре»', 'en': 'Hide in Discover'},
  'disc_hide_watched_movies': {
    'ru': 'Просмотренные фильмы',
    'en': 'Watched movies',
  },
  'disc_hide_watched_series': {
    'ru': 'Просмотренные сериалы',
    'en': 'Watched series',
  },
  'disc_hide_dropped_movies': {
    'ru': 'Брошенные фильмы',
    'en': 'Dropped movies',
  },
  'disc_hide_dropped_series': {
    'ru': 'Брошенные сериалы',
    'en': 'Dropped series',
  },
  'disc_hide_watchlist_movies': {
    'ru': '«Буду смотреть» — фильмы',
    'en': 'Watchlist — movies',
  },
  'disc_hide_watchlist_series': {
    'ru': '«Буду смотреть» — сериалы',
    'en': 'Watchlist — series',
  },
  'fav_char_set': {
    'ru': 'Сделать любимым персонажем',
    'en': 'Set as favourite character',
  },
  'fav_char_remove': {
    'ru': 'Убрать из любимых',
    'en': 'Remove from favourites',
  },
  'fav_char_title': {'ru': 'Любимый персонаж', 'en': 'Favourite character'},
  'fav_char_from': {'ru': 'из «{title}»', 'en': 'from "{title}"'},
  'drawer_schedule': {'ru': 'Расписание', 'en': 'Schedule'},
  'schedule_empty_title': {'ru': 'Пока нечего ждать', 'en': 'Nothing upcoming'},
  'schedule_empty_sub': {
    'ru': 'Здесь появятся ближайшие серии сериалов из «Сейчас смотрю».',
    'en': 'Upcoming episodes of your in-progress series will show here.',
  },
  'schedule_today': {'ru': 'сегодня', 'en': 'today'},
  'schedule_tomorrow': {'ru': 'завтра', 'en': 'tomorrow'},
  'schedule_in_days': {'ru': 'через {n} дн.', 'en': 'in {n} days'},
  'fav_actor_add': {'ru': 'В любимые актёры', 'en': 'Favourite this actor'},
  'fav_actor_remove': {
    'ru': 'Убрать из любимых',
    'en': 'Remove from favourites',
  },
  'fav_actors_title': {'ru': 'Любимые актёры', 'en': 'Favourite actors'},
  'drawer_news': {'ru': 'Кино-новости', 'en': 'Movie news'},
  'news_empty_title': {'ru': 'Новостей нет', 'en': 'No news'},
  'news_empty_sub': {
    'ru':
        'Не удалось загрузить новости. Проверь соединение и попробуй ещё раз.',
    'en': 'Couldn\'t load news. Check your connection and try again.',
  },
  'news_recent': {'ru': 'только что', 'en': 'just now'},
  'news_hours_ago': {'ru': '{n} ч назад', 'en': '{n}h ago'},
  'news_days_ago': {'ru': '{n} дн назад', 'en': '{n}d ago'},
  'drawer_customize': {'ru': 'Настроить меню', 'en': 'Customize menu'},
  'drawer_customize_sub': {
    'ru': 'Порядок и видимость пунктов бокового меню',
    'en': 'Order and visibility of side-menu items',
  },
  'tv_mode': {'ru': 'Режим для телевизора', 'en': 'TV mode'},
  'tv_mode_sub': {
    'ru': 'Управление с пульта. На Android TV включается сам',
    'en': 'Remote control layout. Turns on by itself on Android TV',
  },
  'about_noto': {
    'ru': 'Анимированные эмодзи — Noto Emoji от Google, лицензия CC BY 4.0',
    'en': 'Animated emoji: Noto Emoji by Google, licensed CC BY 4.0',
  },
  'about_tvdb': {
    'ru': 'Данные о фильмах и сериалах — также TheTVDB (thetvdb.com)',
    'en': 'Movie & TV data also by TheTVDB (thetvdb.com)',
  },
  'undo': {'ru': 'Отменить', 'en': 'Undo'},
  'save': {'ru': 'Сохранить', 'en': 'Save'},
  'delete': {'ru': 'Удалить', 'en': 'Delete'},
  'reset': {'ru': 'Сбросить', 'en': 'Reset'},
  'apply': {'ru': 'Применить', 'en': 'Apply'},
  'done': {'ru': 'Готово', 'en': 'Done'},
  'add': {'ru': 'Добавить', 'en': 'Add'},
  'accept': {'ru': 'Принять', 'en': 'Accept'},
  'decline': {'ru': 'Отклонить', 'en': 'Decline'},
  // ------------------------- Профиль и друзья -------------------------
  'nav_profile': {'ru': 'Профиль', 'en': 'Profile'},
  'profile_about': {'ru': 'О друге', 'en': 'About'},
  'profile_friends': {'ru': 'Друзья', 'en': 'Friends'},
  'profile_join_title': {'ru': 'Друзья в Kadr', 'en': 'Friends on Kadr'},
  'profile_join_sub': {
    'ru':
        'Заведи профиль, добавляй друзей и смотри их просмотры, оценки и списки желаний.',
    'en':
        'Create a profile, add friends and see their watches, ratings and watchlists.',
  },
  'profile_login_cta': {
    'ru': 'Войти или создать профиль',
    'en': 'Sign in or sign up',
  },
  'profile_your_code': {'ru': 'твой код', 'en': 'your code'},
  'profile_code_copied': {'ru': 'Код скопирован', 'en': 'Code copied'},
  'profile_requests': {
    'ru': 'Заявки в друзья · {n}',
    'en': 'Friend requests · {n}',
  },
  'profile_friends_n': {'ru': 'Друзья · {n}', 'en': 'Friends · {n}'},
  'profile_no_friends': {
    'ru': 'Пока никого. Добавь друга по коду.',
    'en': 'No friends yet. Add one by code.',
  },
  'profile_outgoing': {
    'ru': 'Отправленные заявки: {n}',
    'en': 'Sent requests: {n}',
  },
  'profile_edit_name': {'ru': 'Изменить имя', 'en': 'Edit name'},
  'avatar_edit': {'ru': 'Фото профиля', 'en': 'Profile photo'},
  'banner_edit': {'ru': 'Баннер профиля', 'en': 'Profile banner'},
  'banner_change': {'ru': 'Сменить баннер', 'en': 'Change banner'},
  'banner_choose': {'ru': 'Выбрать из галереи', 'en': 'Choose from gallery'},
  'banner_remove': {'ru': 'Убрать баннер', 'en': 'Remove banner'},
  'pick_from_poster': {'ru': 'Из постера фильма', 'en': 'From a movie poster'},
  'pick_from_backdrop': {'ru': 'Из кадра фильма', 'en': 'From a movie still'},
  'pick_media_title_poster': {'ru': 'Постер как фото', 'en': 'Poster as photo'},
  'pick_media_title_backdrop': {
    'ru': 'Кадр как баннер',
    'en': 'Still as banner',
  },
  'pick_media_search': {
    'ru': 'Поиск фильма или сериала',
    'en': 'Search a movie or show',
  },
  'pick_media_hint': {
    'ru': 'Найди фильм или сериал — возьмём его картинку.',
    'en': 'Find a movie or show — we\'ll use its image.',
  },
  'pick_media_empty': {'ru': 'Ничего не нашлось', 'en': 'Nothing found'},
  'pick_media_no_images': {
    'ru': 'Нет доступных кадров',
    'en': 'No images available',
  },
  'cowatch_with_friend': {
    'ru': 'Посмотрел с другом',
    'en': 'Watched with a friend',
  },
  'cowatch_pick_title': {
    'ru': 'С кем смотрели?',
    'en': 'Who did you watch with?',
  },
  'cowatch_with': {'ru': 'С: {names}', 'en': 'With: {names}'},
  'cowatch_change': {'ru': 'Изменить', 'en': 'Change'},
  'cowatch_marked': {
    'ru': 'Отмечено совместно · +{n} друг(а/ей)',
    'en': 'Marked together · +{n} friend(s)',
  },
  'notif_cowatch_title': {
    'ru': 'Совместный просмотр',
    'en': 'Watched together',
  },
  'notif_cowatch_one': {
    'ru': '{name}: вы вместе посмотрели «{title}»',
    'en': '{name}: you watched "{title}" together',
  },
  'notif_cowatch_many': {
    'ru': '{name} и ещё +{n} совместных просмотра',
    'en': '{name} and +{n} more shared views',
  },
  'paste': {'ru': 'Вставить', 'en': 'Paste'},
  'open_link_fail': {
    'ru': 'Не удалось открыть {url}',
    'en': 'Could not open {url}',
  },
  'tmdb_key_title': {'ru': 'Ключ TMDB', 'en': 'TMDB key'},
  'tmdb_key_intro_title': {
    'ru': 'Нужен свой ключ TMDB',
    'en': 'Your own TMDB key is needed',
  },
  'tmdb_key_intro': {
    'ru':
        'Kadr берёт данные о фильмах из TMDB. Ключ бесплатный и личный — '
        'получи свой за пару минут и вставь ниже. Он хранится только на этом устройстве.',
    'en':
        'Kadr gets movie data from TMDB. The key is free and personal — '
        'grab yours in a couple of minutes and paste it below. It stays only on this device.',
  },
  'tmdb_key_step1': {
    'ru': 'Зарегистрируйся на themoviedb.org (бесплатно).',
    'en': 'Sign up at themoviedb.org (free).',
  },
  'tmdb_key_step2': {
    'ru': 'Настройки → API → создай ключ (тип Developer).',
    'en': 'Settings → API → create a key (Developer type).',
  },
  'tmdb_key_step3': {
    'ru': 'Скопируй «API Read Access Token» (длинный, начинается с eyJ…).',
    'en': 'Copy the "API Read Access Token" (long, starts with eyJ…).',
  },
  'tmdb_key_step4': {
    'ru': 'Вставь его в поле ниже и сохрани.',
    'en': 'Paste it into the field below and save.',
  },
  'tmdb_key_form_note': {
    'ru':
        'При создании ключа TMDB попросит заполнить анкету — название '
        'приложения, ссылку на сайт, описание. Вписывай что угодно: TMDB это '
        'не проверяет и ни на что не влияет. Не переживай.',
    'en':
        'When creating the key, TMDB asks you to fill a short form — app '
        'name, website URL, description. Put anything you like: TMDB does not '
        'verify it and it affects nothing. No worries.',
  },
  'tmdb_key_open': {
    'ru': 'Открыть настройки API TMDB',
    'en': 'Open TMDB API settings',
  },
  'tmdb_key_field': {
    'ru': 'TMDB Read Access Token',
    'en': 'TMDB Read Access Token',
  },
  'tmdb_key_hint': {'ru': 'eyJ…', 'en': 'eyJ…'},
  'kinopoisk_key_field': {
    'ru': 'Ключ ПоискКино (необязательно)',
    'en': 'PoiskKino key (optional)',
  },
  'kinopoisk_key_hint': {
    'ru': 'Только если хочешь источник «ПоискКино»',
    'en': 'Only if you want the "PoiskKino" source',
  },
  'tmdb_key_save_go': {
    'ru': 'Сохранить и продолжить',
    'en': 'Save and continue',
  },
  'tmdb_key_empty': {'ru': 'Вставь токен', 'en': 'Paste a token'},
  'tmdb_key_invalid': {
    'ru': 'Токен не подошёл — проверь и вставь снова',
    'en': "Token didn't work — check and paste again",
  },
  'tmdb_key_saved': {'ru': 'Ключ сохранён', 'en': 'Key saved'},
  'tmdb_key_offline': {
    'ru': 'Не удалось проверить (нет сети) — сохранил, поправишь позже',
    'en': "Couldn't verify (offline) — saved, fix later if needed",
  },
  'api_keys_title': {'ru': 'Ключи доступа', 'en': 'Access keys'},
  'api_keys_sub': {
    'ru': 'Ваш токен TMDB или ключ ПоискКино',
    'en': 'Your TMDB token or PoiskKino key',
  },
  'support_authors': {'ru': 'Поддержать авторов', 'en': 'Support the authors'},
  'support_authors_sub': {
    'ru': 'Boosty — помочь развитию приложения',
    'en': 'Boosty — help the app grow',
  },
  'support_intro': {
    'ru':
        'Kadr — бесплатное приложение с открытым кодом. Любой донат помогает развивать проект.',
    'en':
        'Kadr is a free, open-source app. Any donation helps the project grow.',
  },
  'contact_support': {'ru': 'Связаться с поддержкой', 'en': 'Contact support'},
  'source_code': {'ru': 'Исходный код (GitHub)', 'en': 'Source code (GitHub)'},
  'profile_add_hint': {
    'ru': 'Введи код друга — он покажет его на своём профиле.',
    'en': 'Enter your friend’s code — they can find it on their profile.',
  },
  'profile_friend_code': {'ru': 'Код друга', 'en': 'Friend code'},
  'profile_remove_friend': {'ru': 'Удалить из друзей?', 'en': 'Remove friend?'},
  'profile_remove_q': {
    'ru': 'Убрать {name} из друзей?',
    'en': 'Remove {name} from friends?',
  },
  'profile_logout_q': {
    'ru': 'Выйти из профиля на этом устройстве?',
    'en': 'Sign out on this device?',
  },
  'social_register': {'ru': 'Регистрация', 'en': 'Sign up'},
  'social_login': {'ru': 'Вход', 'en': 'Sign in'},
  'social_intro': {
    'ru':
        'Профиль нужен, чтобы добавлять друзей и видеть их фильмы. Твоя библиотека остаётся на телефоне.',
    'en':
        'A profile lets you add friends and see their films. Your library stays on your phone.',
  },
  'social_name': {'ru': 'Имя', 'en': 'Name'},
  'social_password': {'ru': 'Пароль', 'en': 'Password'},
  'social_logout': {'ru': 'Выйти', 'en': 'Sign out'},
  'social_add_friend': {'ru': 'Добавить друга', 'en': 'Add friend'},
  'social_send_request': {'ru': 'Отправить заявку', 'en': 'Send request'},
  'social_request_sent': {'ru': 'Заявка отправлена', 'en': 'Request sent'},
  'social_now_friends': {
    'ru': 'Теперь вы друзья!',
    'en': 'You are now friends!',
  },
  'social_err_email_taken': {
    'ru': 'Этот email уже занят',
    'en': 'Email already in use',
  },
  'social_err_credentials': {
    'ru': 'Неверный email или пароль',
    'en': 'Wrong email or password',
  },
  'social_err_weak': {
    'ru': 'Пароль не короче 8 символов',
    'en': 'Password must be 8+ characters',
  },
  'social_err_email': {
    'ru': 'Введите корректный email',
    'en': 'Enter a valid email',
  },
  'social_err_name': {'ru': 'Введите имя', 'en': 'Enter a name'},
  'social_err_rate': {
    'ru': 'Слишком много попыток. Попробуйте позже.',
    'en': 'Too many attempts. Try again later.',
  },
  'social_err_user_not_found': {
    'ru': 'Друг по коду не найден',
    'en': 'No user with that code',
  },
  'social_err_network': {
    'ru': 'Нет связи с сервером',
    'en': 'Can’t reach the server',
  },
  'social_err_generic': {
    'ru': 'Что-то пошло не так',
    'en': 'Something went wrong',
  },
  // ------------------------- Код восстановления -------------------------
  'recovery_title': {'ru': 'Код восстановления', 'en': 'Recovery code'},
  'recovery_sub': {'ru': 'Создать новый код', 'en': 'Generate a new code'},
  'recovery_missing': {
    'ru': 'Не задан — создай, чтобы не потерять доступ',
    'en': 'Not set — create one so you don’t lose access',
  },
  'recovery_save_hint': {
    'ru':
        'Сохрани этот код. Он понадобится, чтобы восстановить доступ, если забудешь пароль. Показывается один раз.',
    'en':
        'Save this code. You’ll need it to recover access if you forget your password. Shown once.',
  },
  'recovery_copied': {'ru': 'Код скопирован', 'en': 'Code copied'},
  'recovery_saved': {'ru': 'Я сохранил', 'en': 'I saved it'},
  'recovery_regen_q': {
    'ru': 'Создать новый код? Старый перестанет работать.',
    'en': 'Generate a new code? The old one will stop working.',
  },
  'recovery_regen': {'ru': 'Создать', 'en': 'Generate'},
  'reset_title': {'ru': 'Сброс пароля', 'en': 'Reset password'},
  'reset_hint': {
    'ru': 'Введи email, код восстановления и новый пароль.',
    'en': 'Enter your email, recovery code and a new password.',
  },
  'reset_code': {'ru': 'Код восстановления', 'en': 'Recovery code'},
  'reset_new_password': {'ru': 'Новый пароль', 'en': 'New password'},
  'reset_submit': {'ru': 'Сбросить пароль', 'en': 'Reset password'},
  'reset_forgot': {'ru': 'Забыли пароль?', 'en': 'Forgot password?'},
  'reset_err_code': {
    'ru': 'Введите код восстановления',
    'en': 'Enter the recovery code',
  },
  'reset_err_invalid': {
    'ru': 'Неверный email или код восстановления',
    'en': 'Wrong email or recovery code',
  },
  // ------------------------- Приватность витрины -------------------------
  'privacy_hide_ratings': {
    'ru': 'Скрывать мои оценки',
    'en': 'Hide my ratings',
  },
  'privacy_hide_dates': {
    'ru': 'Скрывать точные даты',
    'en': 'Hide exact dates',
  },
  'privacy_hide_dates_sub': {
    'ru': 'Друзья увидят месяц, но не день',
    'en': 'Friends see the month, not the day',
  },
  // ------------------------------ Облако Kadr ------------------------------
  'set_sec_cloud': {'ru': 'Облако и Claude', 'en': 'Cloud and Claude'},
  'cloud_title': {'ru': 'Облако Kadr', 'en': 'Kadr Cloud'},
  'cloud_sub_off': {
    'ru': 'Библиотека в аккаунте, правки с других устройств и от Claude сразу здесь',
    'en': 'Your library in your account, edits from other devices and Claude show up here',
  },
  'cloud_synced_now': {'ru': 'Синхронизировано только что', 'en': 'Synced just now'},
  'cloud_synced_min': {
    'ru': 'Синхронизировано {n} мин назад',
    'en': 'Synced {n} min ago',
  },
  'cloud_synced_at': {'ru': 'Синхронизировано {time}', 'en': 'Synced {time}'},
  'cloud_syncing': {'ru': 'Синхронизирую…', 'en': 'Syncing…'},
  'cloud_offline': {'ru': 'Нет связи с облаком', 'en': 'Can’t reach the cloud'},
  'cloud_on_q': {
    'ru': 'Библиотека вместе с дневником будет храниться в аккаунте, друзья видят то же, что раньше.',
    'en': 'Your library and diary will be kept in your account, friends see the same as before.',
  },
  'cloud_on': {'ru': 'Включить', 'en': 'Turn on'},
  'cloud_off_q': {
    'ru': 'Копия в облаке сотрётся, библиотека на телефоне останется.',
    'en': 'The cloud copy will be erased, the library on this phone stays.',
  },
  'cloud_off': {'ru': 'Выключить', 'en': 'Turn off'},
  'cloud_claude': {'ru': 'Claude', 'en': 'Claude'},
  'cloud_claude_sub': {
    'ru': 'Отмечает и правит просмотры по твоим словам',
    'en': 'Logs and edits your watches when you ask',
  },
  'cloud_link_get': {'ru': 'Получить ссылку', 'en': 'Get link'},
  'cloud_link_new': {'ru': 'Выдать новую ссылку', 'en': 'Get a new link'},
  'cloud_link_revoke': {'ru': 'Отозвать ссылку', 'en': 'Revoke link'},
  'cloud_link_hint': {
    'ru': 'Добавь ссылку в Claude: Настройки → Коннекторы → Добавить свой коннектор.',
    'en': 'Add the link in Claude: Settings → Connectors → Add custom connector.',
  },
  'cloud_link_active': {
    'ru': 'Ссылка выдана и видна только один раз, новая отзывает старую.',
    'en': 'A link is active and shown only once, a new one revokes the old.',
  },
  'cloud_link_copied': {'ru': 'Ссылка скопирована', 'en': 'Link copied'},
  'cloud_link_copy': {'ru': 'Скопировать', 'en': 'Copy'},
  'cloud_error': {
    'ru': 'Не вышло, проверь связь',
    'en': 'That didn’t work, check your connection',
  },
  // --------------------------- Сравнение вкусов ---------------------------
  'taste_title': {'ru': 'Сравнение вкусов', 'en': 'Taste match'},
  'taste_none': {
    'ru': 'Пока нет общих просмотренных фильмов',
    'en': 'No films you’ve both watched yet',
  },
  'taste_common_n': {'ru': '{n} общих фильмов', 'en': '{n} films in common'},
  'taste_and_more': {'ru': 'и ещё {n}', 'en': 'and {n} more'},
  'taste_you': {'ru': 'Ты', 'en': 'You'},
  'taste_friend': {'ru': 'Друг', 'en': 'Friend'},
  // ------------------------ Уведомления (заявки) ------------------------
  'notif_friend_req_title': {'ru': 'Заявка в друзья', 'en': 'Friend request'},
  'notif_friend_req_one': {
    'ru': '{name} хочет добавить вас в друзья',
    'en': '{name} wants to be your friend',
  },
  'notif_friend_req_many': {
    'ru': '{name} и ещё {n} хотят добавить вас',
    'en': '{name} and {n} more want to add you',
  },
  // --------------------------- Совместные списки ---------------------------
  'sl_section': {'ru': 'Совместные списки', 'en': 'Shared lists'},
  'sl_create': {'ru': 'Совместный список', 'en': 'Shared list'},
  'sl_create_hint': {
    'ru': 'Список, который вы редактируете вместе с друзьями',
    'en': 'A list you and your friends edit together',
  },
  'sl_none': {'ru': 'Пока нет совместных списков', 'en': 'No shared lists yet'},
  'sl_members_n': {'ru': '{n} участн.', 'en': '{n} members'},
  'sl_add_movie': {'ru': 'Добавить фильм', 'en': 'Add film'},
  'sl_search_hint': {'ru': 'Поиск фильма…', 'en': 'Search a film…'},
  'sl_empty': {'ru': 'В списке пока пусто', 'en': 'List is empty'},
  'sl_invite': {'ru': 'Пригласить друга', 'en': 'Invite friend'},
  'sl_rename': {'ru': 'Переименовать', 'en': 'Rename'},
  'sl_delete': {'ru': 'Удалить список', 'en': 'Delete list'},
  'sl_leave': {'ru': 'Выйти из списка', 'en': 'Leave list'},
  'sl_delete_q': {
    'ru': 'Удалить список у всех участников?',
    'en': 'Delete the list for everyone?',
  },
  'sl_leave_q': {'ru': 'Выйти из этого списка?', 'en': 'Leave this list?'},
  'sl_no_friends_to_invite': {
    'ru': 'Все друзья уже в списке',
    'en': 'All friends are already in',
  },
  'sl_add_to_watchlist': {'ru': 'В «Буду смотреть»', 'en': 'Add to watchlist'},
  'sl_added_to_watchlist': {
    'ru': 'Добавлено в «Буду смотреть»',
    'en': 'Added to watchlist',
  },
  'sl_remove_item': {'ru': 'Убрать из списка', 'en': 'Remove from list'},
  // ---------------------------- Активность друзей ----------------------------
  'activity_title': {'ru': 'Активность друзей', 'en': 'Friends activity'},
  'activity_recent': {'ru': 'Недавно у друзей', 'en': 'Recent from friends'},
  'activity_recs': {'ru': 'Советуют друзья', 'en': 'Friends recommend'},
  'activity_recs_sub': {
    'ru': 'Высоко оценили то, что ты ещё не смотрел',
    'en': 'Highly rated by friends, not watched by you',
  },
  'activity_empty': {
    'ru': 'У друзей пока нет активности. Добавь друзей в профиле.',
    'en': 'No friend activity yet. Add friends in your profile.',
  },
  'activity_login': {
    'ru': 'Войди в профиль, чтобы видеть активность друзей',
    'en': 'Sign in to see friends activity',
  },
  'activity_watched': {'ru': 'посмотрел', 'en': 'watched'},
  'activity_wishlisted': {'ru': 'хочет посмотреть', 'en': 'wants to watch'},
  'activity_series': {'ru': 'смотрит сериал', 'en': 'is watching'},
  // --------------------------- Посмотреть вместе ---------------------------
  'together_title': {'ru': 'Посмотреть вместе', 'en': 'Watch together'},
  'together_n': {
    'ru': 'Вы оба хотите посмотреть — {n}',
    'en': 'You both want to watch — {n}',
  },
  // ---------------------------- «Советую тебе» ----------------------------
  'recommend_to_friend': {
    'ru': 'Советовать другу',
    'en': 'Recommend to friend',
  },
  'recommend_title': {'ru': 'Советую «{title}»', 'en': 'Recommend “{title}”'},
  'recommend_note_hint': {
    'ru': 'Заметка (необязательно)',
    'en': 'Note (optional)',
  },
  'recommend_pick_friend': {
    'ru': 'Кому советуешь?',
    'en': 'Recommend to whom?',
  },
  'recommend_sent': {'ru': 'Отправлено {name}', 'en': 'Sent to {name}'},
  'rec_for_you': {'ru': 'Тебе советуют', 'en': 'Recommended to you'},
  'rec_from': {'ru': 'советует {name}', 'en': '{name} recommends'},
  'notif_rec_title': {'ru': 'Тебе советуют фильм', 'en': 'A film for you'},
  'notif_rec_one': {
    'ru': '{name} советует «{title}»',
    'en': '{name} recommends “{title}”',
  },
  'notif_rec_many': {
    'ru': '{name} и ещё {n} советуют тебе фильмы',
    'en': '{name} and {n} more recommend films',
  },
  // ------------------------------ Кинорулетка ------------------------------
  'roulette_title': {'ru': 'Кинорулетка', 'en': 'Movie roulette'},
  'roulette_spin': {'ru': 'Крутить!', 'en': 'Spin!'},
  'roulette_spinning': {'ru': 'Крутим…', 'en': 'Spinning…'},
  'roulette_open': {'ru': 'Открыть', 'en': 'Open'},
  'roulette_src_watchlist': {'ru': 'Мой вишлист', 'en': 'My watchlist'},
  'roulette_src_friends': {'ru': 'Советы друзей', 'en': 'Friends’ picks'},
  'roulette_empty_watchlist': {
    'ru': 'В «Буду смотреть» пусто — добавь фильмы',
    'en': 'Your watchlist is empty — add some films',
  },
  'roulette_empty_friends': {
    'ru': 'Друзья пока ничего не советуют',
    'en': 'No picks from friends yet',
  },
  // -------------------------- Похоже на твой вкус --------------------------
  'for_you_title': {'ru': 'Похоже на твой вкус', 'en': 'Your taste'},
  'for_you_sub': {
    'ru': 'Собрано из фильмов, которые ты оценил высоко',
    'en': 'Built from films you rated highly',
  },
  'for_you_empty': {'ru': 'Нет рекомендаций', 'en': 'No recommendations'},
  'for_you_no_seeds': {
    'ru': 'Оцени несколько фильмов на 7+, и здесь появятся рекомендации',
    'en': 'Rate a few films 7+ and recommendations will appear here',
  },
  'select_all': {'ru': 'Выбрать все', 'en': 'Select all'},
  'n_selected': {'ru': 'Выбрано: {n}', 'en': '{n} selected'},
  'delete_selected_title': {
    'ru': 'Удалить выбранное?',
    'en': 'Delete selected?',
  },
  'delete_selected_watched': {
    'ru':
        'Отметки о просмотре ({n}) будут убраны. Сами фильмы и сериалы останутся в базе.',
    'en': 'Watch records ({n}) will be removed. Titles stay in the database.',
  },
  'delete_selected_losses': {
    'ru':
        'У части отметок есть оценка, дневник или рецензия. Они пропадут вместе с отметками.',
    'en':
        'Some of these records carry a rating, a diary entry or a review. Those will be removed too.',
  },
  'delete_selected_watchlist': {
    'ru':
        'Выбранное ({n}) уберётся из «Буду смотреть». Из базы фильмы не удаляются.',
    'en':
        'Selected ({n}) will be removed from the watchlist. Titles stay in the database.',
  },
  'removed_n': {'ru': 'Убрано: {n}', 'en': 'Removed: {n}'},
  'mark_watched_selected': {
    'ru': 'Отметить просмотренными',
    'en': 'Mark as watched',
  },
  'add_to_list_selected': {'ru': 'Добавить в список', 'en': 'Add to list'},
  'batch_marked_watched': {
    'ru': 'Отмечено просмотренными: {n}',
    'en': 'Marked as watched: {n}',
  },
  'batch_added_to_list': {
    'ru': 'Добавлено в «{name}»: {n}',
    'en': 'Added to "{name}": {n}',
  },
  'batch_no_movies': {
    'ru': 'В выделении нет фильмов',
    'en': 'No movies in selection',
  },
  'on': {'ru': 'Вкл', 'en': 'On'},
  'off': {'ru': 'Выкл', 'en': 'Off'},
  'soon': {'ru': 'Скоро', 'en': 'Coming soon'},
  'next': {'ru': 'Далее', 'en': 'Next'},
  'start': {'ru': 'Начать', 'en': 'Get started'},
  'skip': {'ru': 'Пропустить', 'en': 'Skip'},
  'ob1_title': {'ru': 'Твоё кино', 'en': 'Your cinema'},
  'ob1_sub': {
    'ru': 'Веди коллекцию просмотренных фильмов и сериалов — красиво и удобно.',
    'en': 'Track the movies and series you\'ve watched — beautifully.',
  },
  'ob2_title': {'ru': 'Оценивай просмотры', 'en': 'Rate every watch'},
  'ob2_sub': {
    'ru':
        'У каждого просмотра своя оценка 1.0–10.0 — мнение меняется при пересмотре.',
    'en':
        'Each viewing has its own 1.0–10.0 rating — opinions change on rewatch.',
  },
  'ob3_title': {'ru': 'Русский и постеры', 'en': 'Russian & posters'},
  'ob3_sub': {
    'ru': 'Названия и обложки подтягиваются автоматически из TMDB и ПоискКино.',
    'en': 'Titles and posters are fetched automatically from TMDB.',
  },
  'ob4_title': {'ru': 'Статистика и списки', 'en': 'Stats & lists'},
  'ob4_sub': {
    'ru': 'Смотри статистику, собирай свои списки и переноси всё бэкапом.',
    'en': 'See your stats, build lists and back everything up.',
  },
  'soon_sub': {
    'ru': 'Этот раздел ещё в разработке',
    'en': 'This section is under construction',
  },

  // ---------------------------- Навигация ----------------------------
  'nav_watchlist': {'ru': 'Буду смотреть', 'en': 'Watchlist'},
  'nav_watched': {'ru': 'Просмотрено', 'en': 'Watched'},
  'nav_discover': {'ru': 'Обзор', 'en': 'Discover'},
  'disc_for_you': {'ru': 'Для вас', 'en': 'For you'},
  'nav_cinema': {'ru': 'В кино', 'en': 'In theaters'},
  'discover_error': {'ru': 'Не удалось загрузить', 'en': 'Failed to load'},
  'retry': {'ru': 'Повторить', 'en': 'Retry'},
  'added_to_watchlist': {
    'ru': 'Добавлено в «Буду смотреть»',
    'en': 'Added to watchlist',
  },
  'added_to_watched': {
    'ru': 'Отмечено просмотренным',
    'en': 'Marked as watched',
  },
  'in_library': {'ru': 'В библиотеке', 'en': 'In library'},
  'drawer_home': {'ru': 'Главная', 'en': 'Home'},
  'drawer_search': {'ru': 'Поиск фильмов', 'en': 'Search movies'},
  'drawer_stats': {'ru': 'Статистика', 'en': 'Statistics'},
  'stat_watched': {'ru': 'Просмотрено', 'en': 'Watched'},
  'stat_hours': {'ru': 'Часов у экрана', 'en': 'Hours watched'},
  'stat_avg': {'ru': 'Средняя оценка', 'en': 'Average rating'},
  'stat_rated': {'ru': 'Оценено', 'en': 'Rated'},
  'stat_by_year': {'ru': 'Просмотры по годам', 'en': 'Views by year'},
  'stat_scores': {'ru': 'Распределение оценок', 'en': 'Rating distribution'},
  'stat_top': {'ru': 'Топ по вашей оценке', 'en': 'Your top rated'},
  'stat_series': {'ru': 'Сериалы', 'en': 'Series'},
  'stat_episodes': {'ru': 'Серий просмотрено', 'en': 'Episodes watched'},
  'stat_favorites': {'ru': 'В избранном', 'en': 'Favorites'},
  'stat_viewings': {'ru': 'Просмотров всего', 'en': 'Total viewings'},
  'stat_emotions': {'ru': 'Ваши эмоции', 'en': 'Your emotions'},
  'stat_empty': {'ru': 'Пока нет данных для статистики', 'en': 'No data yet'},
  'stat_movies': {'ru': 'Фильмов', 'en': 'Movies'},
  'stat_rewatches': {'ru': 'Пересмотров', 'en': 'Rewatches'},
  'stat_dropped': {'ru': 'Брошено', 'en': 'Dropped'},
  'stat_watchlist': {'ru': 'В планах', 'en': 'Watchlist'},
  'stat_screen_time': {'ru': 'У ЭКРАНА', 'en': 'ON SCREEN'},
  'stat_hours_unit': {'ru': 'ч', 'en': 'h'},
  'stat_days_watching': {
    'ru': '≈ {n} дн. у экрана',
    'en': '≈ {n} days on screen',
  },
  'stat_summary_sub': {
    'ru': '{f} фильмов · {s} сериалов · {e} серий',
    'en': '{f} movies · {s} series · {e} episodes',
  },
  'stat_by_month': {'ru': 'По месяцам', 'en': 'By month'},
  'stat_by_weekday': {'ru': 'По дням недели', 'en': 'By weekday'},
  'stat_by_decade': {'ru': 'Годы выхода', 'en': 'Release years'},
  'stat_split': {'ru': 'Фильмы и сериалы', 'en': 'Movies & series'},
  'stat_vs_kp': {'ru': 'Ты и ПоискКино', 'en': 'You vs PoiskKino'},
  'stat_vs_kp_higher': {
    'ru': 'Ты оцениваешь выше КП на {d}',
    'en': "You rate higher than KP by {d}",
  },
  'stat_vs_kp_lower': {
    'ru': 'Ты оцениваешь ниже КП на {d}',
    'en': 'You rate lower than KP by {d}',
  },
  'stat_vs_kp_same': {
    'ru': 'Твои оценки почти как у КП',
    'en': 'Your ratings match KP',
  },
  'stat_vs_kp_sub': {
    'ru': 'по {n} фильмам с рейтингом КП',
    'en': 'across {n} films rated on KP',
  },
  'stat_records': {'ru': 'Рекорды', 'en': 'Records'},
  'stat_most_active_day': {
    'ru': 'Самый активный день',
    'en': 'Most active day',
  },
  'stat_first_mark': {'ru': 'Первая отметка', 'en': 'First entry'},
  'stat_days_tracked': {'ru': 'Дней в трекере', 'en': 'Days tracked'},
  'stat_avg_runtime': {
    'ru': 'Средняя длина фильма',
    'en': 'Average movie length',
  },
  'stat_longest': {'ru': 'Самый длинный', 'en': 'Longest'},
  'stat_highest': {'ru': 'Высшая оценка', 'en': 'Highest rating'},
  'stat_lowest': {'ru': 'Низшая оценка', 'en': 'Lowest rating'},
  'stat_most_rewatched': {
    'ru': 'Чаще всего пересматриваешь',
    'en': 'Most rewatched',
  },
  'stat_top_series': {'ru': 'Больше всего серий', 'en': 'Most-watched series'},
  'stat_completed': {'ru': 'Пройдено', 'en': 'Completed'},
  'stat_genres': {'ru': 'По жанрам', 'en': 'By genre'},
  'stat_fav_genre': {'ru': 'Любимый жанр', 'en': 'Favorite genre'},
  'stat_activity': {'ru': 'Активность', 'en': 'Activity'},
  'stat_less': {'ru': 'меньше', 'en': 'less'},
  'stat_more': {'ru': 'больше', 'en': 'more'},
  'stat_times_n': {'ru': '×{n}', 'en': '×{n}'},
  'stat_eps_n': {'ru': '{n} сер.', 'en': '{n} ep.'},
  'drawer_lists': {'ru': 'Списки', 'en': 'Lists'},
  'movies_count': {'ru': '{n} фильмов', 'en': '{n} movies'},
  'facts_title': {'ru': 'Знаете ли вы', 'en': 'Did you know'},
  'facts_bloopers': {'ru': 'Киноляпы', 'en': 'Bloopers'},
  'facts_spoiler': {
    'ru': 'Спойлер, нажмите чтобы прочитать',
    'en': 'Spoiler, tap to read',
  },
  'facts_more_n': {'ru': 'Ещё {n}', 'en': '{n} more'},
  'facts_source': {'ru': 'Факты с ПоискКино', 'en': 'Facts from PoiskKino'},
  'bio_awards': {'ru': 'Главные награды', 'en': 'Main awards'},
  'bio_works': {'ru': 'Главные проекты', 'en': 'Main projects'},
  'bio_trivia': {'ru': 'Интересный факт', 'en': 'Fun fact'},
  'read_more': {'ru': 'Читать дальше', 'en': 'Read more'},
  'read_less': {'ru': 'Свернуть', 'en': 'Show less'},
  'person_acting': {'ru': 'Актёр', 'en': 'Actor'},
  'person_writing': {'ru': 'Сценарист', 'en': 'Writer'},
  'person_producing': {'ru': 'Продюсер', 'en': 'Producer'},
  'person_watched_n': {'ru': 'Смотрели {n}', 'en': '{n} watched'},
  'series_count': {'ru': '{n} сериалов', 'en': '{n} series'},
  'list_empty': {'ru': 'Список пуст', 'en': 'Empty list'},
  'my_lists': {'ru': 'Мои списки', 'en': 'My lists'},
  'manage_lists': {'ru': 'Списки', 'en': 'Lists'},
  'new_list': {'ru': 'Новый список', 'en': 'New list'},
  'create': {'ru': 'Создать', 'en': 'Create'},
  'no_lists_yet': {'ru': 'Пока нет своих списков', 'en': 'No custom lists yet'},
  'create_list': {'ru': 'Создать список', 'en': 'Create list'},
  'list_name': {'ru': 'Название списка', 'en': 'List name'},
  'delete_list': {'ru': 'Удалить список', 'en': 'Delete list'},
  'list_items_one': {'ru': '{n} позиция', 'en': '{n} title'},
  'list_items_few': {'ru': '{n} позиции', 'en': '{n} titles'},
  'list_items_many': {'ru': '{n} позиций', 'en': '{n} titles'},
  'list_seen_of': {
    'ru': 'Посмотрено {a} из {b}',
    'en': 'Watched {a} of {b}',
  },
  'list_stat_seen': {'ru': 'посмотрено', 'en': 'watched'},
  'list_stat_avg': {'ru': 'средняя', 'en': 'average'},
  'list_stat_left': {'ru': 'осталось', 'en': 'left'},
  'list_hours': {'ru': 'ч', 'en': 'h'},
  'list_f_all': {'ru': 'Все', 'en': 'All'},
  'list_f_unseen': {'ru': 'Не смотрел', 'en': 'Not seen'},
  'list_f_seen': {'ru': 'Смотрел', 'en': 'Seen'},
  'list_sort_own': {'ru': 'Свой порядок', 'en': 'My order'},
  'list_sort_title': {'ru': 'По названию', 'en': 'By title'},
  'list_sort_score': {'ru': 'По оценке', 'en': 'By rating'},
  'list_sort_year': {'ru': 'По году', 'en': 'By year'},
  'lists_sort_recent': {'ru': 'Недавние', 'en': 'Recent'},
  'lists_sort_size': {'ru': 'По размеру', 'en': 'By size'},
  'list_desc': {'ru': 'Описание', 'en': 'Description'},
  'list_edit': {'ru': 'Изменить список', 'en': 'Edit list'},
  'list_reorder': {'ru': 'Изменить порядок', 'en': 'Reorder'},
  'list_removed': {
    'ru': '«{title}» убран из списка',
    'en': '“{title}” removed from the list',
  },
  'list_deleted': {
    'ru': 'Список «{name}» удалён',
    'en': 'List “{name}” deleted',
  },
  'list_act_open': {'ru': 'Открыть', 'en': 'Open'},
  'list_act_move': {'ru': 'Переставить в списке', 'en': 'Move in the list'},
  'list_act_other': {
    'ru': 'Добавить в другой список',
    'en': 'Add to another list',
  },
  'list_act_remove': {'ru': 'Убрать из списка', 'en': 'Remove from the list'},
  'list_base_hint': {
    'ru': 'Удалить фильм из базы можно только в его карточке.',
    'en': 'You can delete a title from your library only on its page.',
  },
  'list_tv': {'ru': 'сериал', 'en': 'series'},
  'list_empty_hint': {
    'ru': 'Добавьте сюда фильмы и сериалы кнопкой «Добавить».',
    'en': 'Add movies and series here with the “Add” button.',
  },
  'list_add': {'ru': 'Добавить', 'en': 'Add'},
  'list_add_title': {'ru': 'Добавить в список', 'en': 'Add to list'},
  'list_add_search': {
    'ru': 'Фильмы и сериалы из библиотеки',
    'en': 'Movies and series from your library',
  },
  'list_shared': {'ru': 'Совместный', 'en': 'Shared'},
  'list_place_n': {'ru': '№{n} в списке', 'en': '#{n} in the list'},
  'drawer_settings': {'ru': 'Настройки', 'en': 'Settings'},
  'drawer_about': {'ru': 'О приложении', 'en': 'About'},
  'version': {'ru': 'Версия', 'en': 'Version'},
  'about_attribution': {
    'ru':
        'Данные о фильмах — TMDB и ПоискКино. Продукт использует API TMDB, но не одобрен и не сертифицирован TMDB.',
    'en':
        'Movie data by TMDB and PoiskKino. This product uses the TMDB API but is not endorsed or certified by TMDB.',
  },
  'search_hint': {'ru': 'Фильмы и сериалы…', 'en': 'Movies and series…'},
  'search_all_hint': {
    'ru': 'Фильмы, сериалы, актёры…',
    'en': 'Movies, series, actors…',
  },
  // Разделы общей выдачи поиска в «Обзоре».
  'search_people': {'ru': 'Люди', 'en': 'People'},
  'search_titles': {'ru': 'Фильмы и сериалы', 'en': 'Movies and series'},

  // ---------------------------- Настройки ----------------------------
  'settings_title': {'ru': 'Настройки', 'en': 'Settings'},
  // Разделы экрана настроек: заголовок и подсказка «что внутри» для свёрнутого.
  'set_hint_appearance': {
    'ru': 'Тема, цвета, чёрный фон, иконка приложения',
    'en': 'Theme, colours, pure black, app icon',
  },
  'set_group_interface': {'ru': 'Интерфейс', 'en': 'Interface'},
  'set_hint_interface': {
    'ru': 'Стартовый экран, нижнее и боковое меню, формат даты, кнопка «+», режим ТВ',
    'en': 'Start screen, bottom bar and side menu, date format, + button, TV mode',
  },
  'set_side_menu': {'ru': 'Боковое меню', 'en': 'Side menu'},
  'set_nav_style': {'ru': 'Нижнее меню', 'en': 'Bottom bar'},
  'nav_style_floating': {'ru': 'Плавающее', 'en': 'Floating'},
  'nav_style_floating_sub': {'ru': 'Висит над лентой', 'en': 'Floats above the feed'},
  'nav_style_classic': {'ru': 'Классическое', 'en': 'Classic'},
  'nav_style_classic_sub': {'ru': 'Полоса во всю ширину, как раньше', 'en': 'Full-width bar, as before'},
  'set_hint_discover': {
    'ru': 'Просмотренное, брошенное и «Буду смотреть» в подборках',
    'en': 'Watched, dropped and watchlist titles in recommendations',
  },
  'set_group_catalog': {'ru': 'База фильмов', 'en': 'Movie database'},
  'set_hint_catalog': {
    'ru': 'TMDB или ПоискКино, ключи доступа',
    'en': 'TMDB or PoiskKino, access keys',
  },
  'set_group_tracking': {'ru': 'Отметки просмотра', 'en': 'Watch tracking'},
  'set_hint_tracking': {
    'ru': 'Серии по порядку, невышедшие серии, дневник',
    'en': 'Episodes in order, unaired episodes, diary',
  },
  'set_group_notifications': {'ru': 'Уведомления', 'en': 'Notifications'},
  'set_hint_notifications': {
    'ru': 'О новых сериях: баннер в приложении и пуши',
    'en': 'New episodes: in-app banner and push',
  },
  'set_group_sync': {'ru': 'Бэкап и синхронизация', 'en': 'Backup & sync'},
  'set_hint_sync': {
    'ru': 'Автобэкап, WebDAV, копия в файл',
    'en': 'Auto backup, WebDAV, backup file',
  },
  'set_backup_file': {'ru': 'Копия в файл', 'en': 'Backup file'},
  'set_backup_file_sub': {
    'ru': 'Создать или восстановить копию, импорт CSV из других трекеров',
    'en': 'Create or restore a backup, import CSV from other trackers',
  },
  'set_group_import': {
    'ru': 'Импорт и автоотметки',
    'en': 'Import & auto-tracking',
  },
  'set_hint_import': {
    'ru': 'TV Time, Plex, Jellyfin, Kodi',
    'en': 'TV Time, Plex, Jellyfin, Kodi',
  },
  'set_scrobble': {
    'ru': 'Автоотметки из плееров',
    'en': 'Auto-tracking from players',
  },
  'set_scrobble_sub': {
    'ru': 'Plex, Jellyfin и Kodi сами отмечают просмотренное',
    'en': 'Plex, Jellyfin and Kodi log what you watch',
  },
  'set_group_storage': {'ru': 'Память и сброс', 'en': 'Storage & reset'},
  'set_hint_storage': {
    'ru': 'Кэш картинок, удаление всех данных',
    'en': 'Image cache, delete all data',
  },
  'set_group_support': {'ru': 'Поддержать проект', 'en': 'Support the project'},
  'set_hint_support': {
    'ru': 'Boosty, DonationAlerts, Lava.top',
    'en': 'Boosty, DonationAlerts, Lava.top',
  },
  'set_hint_about': {
    'ru': 'Обновления, версия, исходный код, связь с нами',
    'en': 'Updates, version, source code, contact',
  },
  'set_about_kadr': {'ru': 'О Kadr', 'en': 'About Kadr'},
  'set_about_kadr_sub': {
    'ru': 'Версия, авторы, источники данных',
    'en': 'Version, credits, data sources',
  },
  // Хаб настроек и раздел «Аккаунт».
  'set_sec_look': {
    'ru': 'Вид и поведение',
    'en': 'Look & behaviour',
  },
  'set_sec_library': {
    'ru': 'Библиотека и данные',
    'en': 'Library & data',
  },
  'set_group_account': {
    'ru': 'Аккаунт',
    'en': 'Account',
  },
  'set_hint_account': {
    'ru': 'Почта, код восстановления, приватность, выход',
    'en': 'Email, recovery code, privacy, sign out',
  },
  'set_account_out_sub': {
    'ru': 'Нужен для друзей и ленты. Библиотека работает и без него',
    'en': 'Needed for friends and the feed. Your library works without it',
  },
  'set_sec_privacy': {
    'ru': 'Что видят друзья',
    'en': 'What friends see',
  },
  'privacy_hide_ratings_sub': {
    'ru': 'Друзья увидят просмотр, но не оценку',
    'en': 'Friends see the watch, not the score',
  },
  'set_account_email_sub': {
    'ru': 'Почта аккаунта. Нажми, чтобы скопировать',
    'en': 'Account email. Tap to copy',
  },
  'set_email_copied': {
    'ru': 'Почта скопирована',
    'en': 'Email copied',
  },
  'appearance': {'ru': 'Внешний вид', 'en': 'Appearance'},
  'start_screen': {'ru': 'Экран при запуске', 'en': 'Start screen'},
  // --------------------------- Иконка приложения ---------------------------
  'app_icon': {'ru': 'Иконка приложения', 'en': 'App icon'},
  'app_icon_hint': {
    'ru':
        'Иконка на рабочем столе обновится за пару секунд. '
        'Некоторые оболочки показывают новую только после перезапуска.',
    'en':
        'The home screen icon updates within a couple of seconds. '
        'Some launchers show it only after a restart.',
  },
  'app_icon_glow': {'ru': 'Сияние', 'en': 'Glow'},
  'app_icon_graphite': {'ru': 'Бирюза на графите', 'en': 'Teal on graphite'},
  'app_icon_ink': {'ru': 'Тёмный на бирюзе', 'en': 'Dark on teal'},
  'app_icon_white': {'ru': 'Белый на бирюзе', 'en': 'White on teal'},
  'app_icon_changed': {'ru': 'Иконка изменена', 'en': 'Icon changed'},
  'app_icon_failed': {
    'ru': 'Не удалось сменить иконку',
    'en': 'Could not change the icon',
  },
  'custom_icon': {'ru': 'Своя иконка', 'en': 'Custom icon'},
  'custom_icon_sub': {
    'ru': 'Ярлык на рабочем столе в ваших цветах',
    'en': 'A home screen shortcut in your colours',
  },
  'custom_icon_warning': {
    'ru':
        'Это НЕ замена иконки приложения, а новый ярлык на рабочем столе: '
        'произвольный цвет Android разрешает только ярлыкам. Обычная иконка '
        'останется на месте — её колеровка выбирается выше.',
    'en':
        'This does NOT replace the app icon — it adds a new home screen '
        'shortcut: Android allows custom colours only for shortcuts. The regular '
        'icon stays as it is; pick its colourway above.',
  },
  'custom_icon_bg': {'ru': 'Цвет фона', 'en': 'Background colour'},
  'custom_icon_mark': {'ru': 'Цвет знака', 'en': 'Mark colour'},
  'custom_icon_pin': {
    'ru': 'Добавить ярлык на стол',
    'en': 'Add shortcut to home screen',
  },
  'custom_icon_sent': {
    'ru': 'Запрос отправлен — подтвердите в лаунчере',
    'en': 'Request sent — confirm it in your launcher',
  },
  'custom_icon_failed': {
    'ru': 'Не удалось добавить ярлык',
    'en': 'Could not add the shortcut',
  },
  'custom_icon_unsupported': {
    'ru': 'Лаунчер не умеет добавлять ярлыки — на нём эта функция недоступна',
    'en': 'Your launcher does not support pinned shortcuts',
  },
  'date_format': {'ru': 'Формат даты', 'en': 'Date format'},
  'date_format_long': {
    'ru': 'Как «24 июня 2026»',
    'en': 'Like “June 24, 2026”',
  },
  'date_format_numeric': {'ru': 'Как «24.06.2026»', 'en': 'Like “24.06.2026”'},
  'language': {'ru': 'Язык', 'en': 'Language'},
  'theme_mode': {'ru': 'Тема', 'en': 'Theme'},
  'theme_light': {'ru': 'Светлая', 'en': 'Light'},
  'theme_dark': {'ru': 'Тёмная', 'en': 'Dark'},
  'theme_system': {'ru': 'Системная', 'en': 'System'},
  'theme_auto': {'ru': 'Авто (по времени)', 'en': 'Auto (by time)'},
  'dynamic_color': {'ru': 'Цвета из обоев', 'en': 'Wallpaper colours'},
  'dynamic_color_sub': {
    'ru': 'Material You, Android 12 и новее',
    'en': 'Material You, Android 12 and later',
  },
  'amoled': {'ru': 'Чёрный фон', 'en': 'Pure black'},
  'amoled_sub': {
    'ru': 'Чёрный вместо серого в тёмной теме',
    'en': 'Black instead of grey in the dark theme',
  },
  'theme_presets': {'ru': 'Палитры', 'en': 'Palettes'},
  'theme_color': {'ru': 'Цвет оформления', 'en': 'Theme color'},
  'theme_color_custom': {'ru': 'Свой цвет', 'en': 'Custom color'},
  'theme_intensity': {'ru': 'Насыщенность', 'en': 'Intensity'},
  'theme_vibrant': {'ru': 'Сочно', 'en': 'Vivid'},
  'theme_faithful': {'ru': 'Точь-в-точь', 'en': 'Exact'},
  'movie_source': {'ru': 'Источник данных', 'en': 'Data source'},
  'movie_source_sub': {
    'ru': 'Откуда брать названия, постеры и данные',
    'en': 'Where to get titles, posters and data',
  },
  'data': {'ru': 'Данные', 'en': 'Data'},
  'sync_backup': {'ru': 'Синхронизация и бэкап', 'en': 'Sync & backup'},
  'create_backup': {'ru': 'Создать резервную копию', 'en': 'Create backup'},
  'create_backup_sub': {
    'ru': 'Поделиться файлом (Telegram, Диск, …)',
    'en': 'Share a file (Telegram, Drive, …)',
  },
  'restore_backup': {'ru': 'Восстановить из копии', 'en': 'Restore backup'},
  'restore_backup_sub': {
    'ru': 'Выбрать файл резервной копии',
    'en': 'Pick a backup file',
  },
  'backup_contents': {
    'ru':
        'В копии: библиотека, просмотры, оценки, дневник, рецензии, списки, любимые актёры, свои постеры и фото дневника. Ключи TMDB и вход в аккаунт вводятся заново.',
    'en':
        'A backup holds your library, viewings, ratings, diary, reviews, lists, favourite actors, custom posters and diary photos. API keys and your account sign-in are entered again.',
  },
  'restore_mode_when': {
    'ru': 'Копия от {when}.',
    'en': 'Backup from {when}.',
  },
  'restore_mode_body': {
    'ru':
        'В библиотеке уже есть записи. «{add}» сложит их с копией, ничего не пропадёт. «{replace}» оставит только то, что в копии: отмеченное после неё исчезнет.',
    'en':
        'Your library already has entries. “{add}” combines them with the backup, nothing is lost. “{replace}” keeps only what the backup holds: anything marked after it disappears.',
  },
  'restore_skipped_n': {
    'ru': 'Не прочиталось записей: {n}',
    'en': 'Entries that could not be read: {n}',
  },
  'backup_hint': {
    'ru':
        'Перенос на новый телефон: создайте копию здесь и восстановите её на новом устройстве.',
    'en':
        'Moving to a new phone: create a backup here and restore it on the new device.',
  },
  'backup_import_ok': {
    'ru': 'Библиотека восстановлена',
    'en': 'Library restored',
  },
  'backup_import_fail': {
    'ru': 'Не удалось прочитать файл',
    'en': 'Could not read file',
  },
  'clear_all_data': {'ru': 'Очистить все данные', 'en': 'Clear all data'},
  'clear_all_data_sub': {
    'ru': 'Удалить все просмотры, списки, оценки и сериалы',
    'en': 'Delete all watches, lists, ratings and series',
  },
  'clear_image_cache': {
    'ru': 'Очистить кэш изображений',
    'en': 'Clear image cache',
  },
  'clear_image_cache_sub': {
    'ru': 'Постеры и картинки перекачаются заново',
    'en': 'Posters and images will re-download',
  },
  'cache_cleared': {
    'ru': 'Кэш изображений очищен',
    'en': 'Image cache cleared',
  },
  'clear_all_title': {'ru': 'Очистить все данные?', 'en': 'Clear all data?'},
  'clear_all_body': {
    'ru':
        'Все просмотры, оценки, списки, избранное и сериалы будут удалены безвозвратно. Останутся только ленты «Обзор» и «В кино». Сделайте бэкап заранее, если нужно сохранить.',
    'en':
        'All watches, ratings, lists, favorites and series will be deleted permanently. Only the Discover and In theaters feeds remain. Make a backup first if you want to keep the data.',
  },
  'clear_all_done': {'ru': 'Все данные очищены', 'en': 'All data cleared'},
  'clear': {'ru': 'Очистить', 'en': 'Clear'},
  'about': {'ru': 'О приложении', 'en': 'About'},
  'about_sub': {
    'ru': 'Трекер просмотренных фильмов и сериалов',
    'en': 'Watched movies and series tracker',
  },

  // ----------------------- Оценки-настроения -----------------------
  'mood_awful': {'ru': 'Ужасно', 'en': 'Awful'},
  'mood_bad': {'ru': 'Плохо', 'en': 'Bad'},
  'mood_meh': {'ru': 'Так себе', 'en': 'Meh'},
  'mood_good': {'ru': 'Хорошо', 'en': 'Good'},
  'mood_great': {'ru': 'Отлично', 'en': 'Great'},
  'mood_fantastic': {'ru': 'Восхитительно', 'en': 'Fantastic'},

  // -------------------------- Детали фильма --------------------------
  'overview': {'ru': 'Описание', 'en': 'Overview'},
  'genres': {'ru': 'Жанры', 'en': 'Genres'},
  'cast': {'ru': 'В ролях', 'en': 'Cast'},
  'director': {'ru': 'Режиссёр', 'en': 'Director'},
  'budget': {'ru': 'Бюджет', 'en': 'Budget'},
  'revenue': {'ru': 'Сборы', 'en': 'Box office'},
  'tab_info': {'ru': 'Инфо', 'en': 'Info'},
  'tab_reviews': {'ru': 'Отзывы', 'en': 'Reviews'},
  'act_watched': {'ru': 'Просмотрено', 'en': 'Watched'},
  'act_lists': {'ru': 'Списки', 'en': 'Lists'},
  'act_watchlist': {'ru': 'Буду смотреть', 'en': 'Watchlist'},
  'act_favorite': {'ru': 'Избранное', 'en': 'Favorite'},
  'when_watched_q': {
    'ru': 'Когда вы его посмотрели?',
    'en': 'When did you watch it?',
  },
  'when_unknown': {'ru': 'Неизвестная дата', 'en': 'Unknown date'},
  'when_just_finished': {'ru': 'Только что завершил', 'en': 'Just finished'},
  'when_pick_date': {'ru': 'Выберите дату', 'en': 'Pick a date'},

  // -------------------------- Библиотека --------------------------
  'your_rating': {'ru': 'Ваша оценка', 'en': 'Your rating'},
  'rate_it': {'ru': 'Оцените фильм', 'en': 'Rate this movie'},
  'not_rated': {'ru': 'Без оценки', 'en': 'Not rated'},
  'viewings_n': {'ru': 'Просмотров: {n}', 'en': 'Viewings: {n}'},
  'watched_month': {
    'ru': '{month} {year} г.',
    'en': '{month} {year}',
  },
  'watched_date': {'ru': 'Дата просмотра: {date}', 'en': 'Watched on {date}'},
  'lib_empty_watched': {
    'ru': 'Пока нет просмотренных фильмов',
    'en': 'No watched movies yet',
  },
  'lib_empty_watchlist': {
    'ru': 'Список «Буду смотреть» пуст',
    'en': 'Your watchlist is empty',
  },
  'lib_count': {'ru': 'Всего: {n}', 'en': 'Total: {n}'},
  'sort_newest': {'ru': 'Сначала новые', 'en': 'Newest first'},
  'sort_oldest': {'ru': 'Сначала старые', 'en': 'Oldest first'},
  'episodes_n': {'ru': '{n} серий', 'en': '{n} episodes'},
  'episodes_section': {'ru': 'Серии', 'en': 'Episodes'},
  'season_n': {'ru': 'Сезон {n}', 'en': 'Season {n}'},
  'more_episodes': {'ru': '+ ещё {n} серий', 'en': '+ {n} more episodes'},
  'all_episodes': {'ru': 'Все серии', 'en': 'All episodes'},
  'mark_upto': {'ru': 'Отметить по эту', 'en': 'Mark up to here'},
  'network_error': {'ru': 'Ошибка сети', 'en': 'Network error'},
  'no_episodes': {
    'ru': 'Не удалось загрузить серии',
    'en': 'Could not load episodes',
  },
  'link_hint': {
    'ru':
        'Сериал мог сохраниться другим названием (напр. латиницей). Найдите его в базе вручную — отметки серий сохранятся.',
    'en':
        'The series may be saved under another title. Find it manually — your episode marks are kept.',
  },
  'link_find': {'ru': 'Найти в TMDB', 'en': 'Find on TMDB'},
  'link_hint_field': {
    'ru': 'Название сериала (кириллицей)',
    'en': 'Series name',
  },
  'now_watching': {'ru': 'Сейчас смотрю', 'en': 'Now watching'},
  'now_watching_empty': {
    'ru': 'Начните смотреть сериал — он появится здесь',
    'en': 'Start a series — it will show up here',
  },
  'next_episode': {'ru': 'Дальше', 'en': 'Next up'},
  'seen_of': {'ru': 'Просмотрено {n} из {m}', 'en': '{n} of {m} watched'},
  'filter_all': {'ru': 'Все', 'en': 'All'},
  'filter_movies': {'ru': 'Фильмы', 'en': 'Movies'},
  'filter_series': {'ru': 'Сериалы', 'en': 'Series'},

  // ---------------------- Вид галереи и сортировка ----------------------
  'view_mode': {'ru': 'Вид', 'en': 'View'},
  'view_list': {'ru': 'Список', 'en': 'List'},
  'view_posters': {'ru': 'Постеры', 'en': 'Posters'},
  'view_banners': {'ru': 'Баннеры', 'en': 'Banners'},
  'sort': {'ru': 'Сортировка', 'en': 'Sort'},
  'sort_date_new': {'ru': 'Сначала новые', 'en': 'Newest first'},
  'sort_date_old': {'ru': 'Сначала старые', 'en': 'Oldest first'},
  'sort_rating': {'ru': 'Рейтинг источника', 'en': 'Source rating'},
  'sort_my_score': {'ru': 'Моя оценка', 'en': 'My rating'},
  'sort_runtime_long': {'ru': 'Сначала длинные', 'en': 'Longest first'},
  'sort_runtime_short': {'ru': 'Сначала короткие', 'en': 'Shortest first'},
  'sort_title': {'ru': 'По названию', 'en': 'By title'},
  'sort_year': {'ru': 'По году', 'en': 'By year'},
  'filter_genre': {'ru': 'Жанр', 'en': 'Genre'},
  'filter_year': {'ru': 'Год выхода', 'en': 'Release year'},
  'all_genres': {'ru': 'Все жанры', 'en': 'All genres'},
  'all_years': {'ru': 'Все годы', 'en': 'All years'},
  'sort_popular': {'ru': 'Популярные', 'en': 'Popular'},
  'sort_top_rated': {'ru': 'Высокий рейтинг', 'en': 'Top rated'},
  'sort_new_release': {'ru': 'Новинки', 'en': 'New releases'},
  'nothing_found': {'ru': 'Ничего не найдено', 'en': 'Nothing found'},
  'no_connection': {
    'ru': 'Нет подключения к интернету',
    'en': 'No internet connection',
  },
  'load_more': {'ru': 'Загрузить ещё', 'en': 'Load more'},
  'rate_after_watch': {
    'ru': 'Посмотрите фильм, чтобы его оценить',
    'en': 'Watch the movie to rate it',
  },
  'copied': {'ru': 'Скопировано', 'en': 'Copied'},
  'view_poster': {'ru': 'Открыть постер', 'en': 'Open poster'},
  'rewatch': {'ru': 'Повтор', 'en': 'Rewatch'},
  'rewatch_full': {'ru': 'Повторный просмотр', 'en': 'Rewatched'},
  'rewatches_n': {'ru': 'Повторов: {n}', 'en': 'Rewatches: {n}'},
  'mark_watched': {'ru': 'Отметить просмотр', 'en': 'Log a watch'},
  'add_watchlist': {'ru': 'Буду смотреть', 'en': 'Watchlist'},
  'in_watchlist': {'ru': 'В списке', 'en': 'In watchlist'},
  'kp_rating': {'ru': 'ПоискКино', 'en': 'PoiskKino'},

  // ---------------------- Когда посмотрели ----------------------
  'when_today': {'ru': 'Сегодня', 'en': 'Today'},
  'when_yesterday': {'ru': 'Вчера', 'en': 'Yesterday'},
  'when_now': {'ru': 'Только что', 'en': 'Just now'},
  'viewing_added': {
    'ru': 'Отмечено как просмотрено',
    'en': 'Marked as watched',
  },
  'rewatch_added': {
    'ru': 'Добавлен повторный просмотр',
    'en': 'Rewatch logged',
  },

  // ------------------- Оценки по просмотрам -------------------
  'overall_score': {'ru': 'Общая оценка', 'en': 'Overall rating'},
  'current_viewing_score': {
    'ru': 'Оценка текущего просмотра',
    'en': 'Current viewing rating',
  },
  'per_viewing_scores': {
    'ru': 'Оценки по просмотрам',
    'en': 'Ratings per viewing',
  },
  'score_comparison': {
    'ru': 'Как менялась оценка',
    'en': 'How your rating changed',
  },
  'rate_this_viewing': {'ru': 'Оценка просмотра', 'en': 'Rate this viewing'},
  'remove_score': {'ru': 'Убрать оценку', 'en': 'Clear rating'},
  'cmp_improved': {
    'ru': 'Мнение улучшилось на {d}',
    'en': 'Opinion improved by {d}',
  },
  'cmp_dropped': {
    'ru': 'Мнение ухудшилось на {d}',
    'en': 'Opinion dropped by {d}',
  },
  'cmp_same': {'ru': 'Оценка не изменилась', 'en': 'Rating unchanged'},
  'viewing_n': {'ru': '{n}-й просмотр', 'en': 'Viewing {n}'},
  'edit_viewing': {'ru': 'Просмотр', 'en': 'Viewing'},
  'delete_viewing': {'ru': 'Удалить просмотр', 'en': 'Delete viewing'},
  'date_time': {'ru': 'Дата и время', 'en': 'Date & time'},
  'clear_date': {'ru': 'Убрать дату', 'en': 'Clear date'},
  'viewing_deleted': {'ru': 'Просмотр удалён', 'en': 'Viewing deleted'},

  // ---------------------- Доработки карточки / сериалов ----------------------
  'no_rating_yet': {'ru': 'Оценка не выбрана', 'en': 'No rating yet'},
  'undo_watch': {'ru': 'Отменить просмотр', 'en': 'Undo watch'},
  'watch_undone': {'ru': 'Просмотр отменён', 'en': 'Watch undone'},
  'unwatched': {'ru': 'Убрано из просмотренного', 'en': 'Removed from watched'},
  'rate_series': {'ru': 'Оценить сериал', 'en': 'Rate series'},
  'series_rating': {'ru': 'Оценка сериала', 'en': 'Series rating'},
  'avg_of_episodes': {'ru': 'Средняя по сериям', 'en': 'Episode average'},
  'rate_season': {'ru': 'Оценить сезон', 'en': 'Rate season'},
  'season_rated': {
    'ru': 'Оценено серий: {n} · {v}',
    'en': 'Rated {n} episodes · {v}',
  },
  'season_no_watched': {
    'ru': 'В сезоне нет просмотренных серий для оценки',
    'en': 'No watched episodes in this season to rate',
  },
  'season_date': {'ru': 'Дата просмотра сезона', 'en': 'Season watch date'},
  'season_dated': {
    'ru': 'Дата задана для {n} серий',
    'en': 'Date set for {n} episodes',
  },
  'season_dates_replace_title': {
    'ru': 'Заменить даты серий?',
    'en': 'Replace episode dates?',
  },
  'season_dates_replace_body': {
    'ru':
        'У серий сезона проставлены разные даты ({n} дней просмотра). Они будут заменены одной. Продолжить?',
    'en':
        'Season episodes have different dates ({n} watch days). They will be collapsed into one. Continue?',
  },
  'replace': {'ru': 'Заменить', 'en': 'Replace'},
  'season_done_undated': {
    'ru': 'Сезон {n} отмечен без даты — не попадает в ленту «Просмотрено»',
    'en': "Season {n} marked without a date — won't appear in the Watched feed",
  },
  'restrict_unaired': {
    'ru': 'Не отмечать невышедшие серии',
    'en': 'Block unaired episodes',
  },
  'restrict_unaired_sub': {
    'ru': 'Серию, которая ещё не вышла, нельзя отметить или оценить',
    'en': "Can't mark or rate an episode that hasn't aired yet",
  },
  'episode_not_aired': {
    'ru': 'Серия ещё не вышла',
    'en': "Episode hasn't aired yet",
  },
  'not_aired_badge': {'ru': 'скоро', 'en': 'soon'},
  'series_avg_locked': {
    'ru':
        'Оценка считается по оценкам серий. Уберите оценки серий, чтобы поставить вручную.',
    'en':
        'Rating is the episode average. Clear episode ratings to set it manually.',
  },
  'mark_season': {'ru': 'Отметить весь сезон', 'en': 'Mark whole season'},
  'unmark_season': {'ru': 'Снять весь сезон', 'en': 'Unmark whole season'},
  'season_done': {'ru': 'Сезон {n} отмечен', 'en': 'Season {n} marked'},
  'unmark_season_confirm': {
    'ru': 'Снять весь сезон {n}?',
    'en': 'Unmark whole season {n}?',
  },
  'unmark_season_confirm_body': {
    'ru': 'Просмотры {c} серий будут удалены вместе с датами и оценками. '
        'Отменить это нельзя.',
    'en': 'Watch records for {c} episodes will be deleted along with their '
        'dates and ratings. This cannot be undone.',
  },
  'unmark_season_action': {'ru': 'Снять', 'en': 'Unmark'},
  'watch_again': {'ru': 'Смотрел ещё раз', 'en': 'Watched again'},
  'season_mark_when': {
    'ru': 'Когда вы посмотрели сезон {n}?',
    'en': 'When did you watch season {n}?',
  },
  'season_mark_sub': {
    'ru': 'Отметить все {n} серий сезона',
    'en': 'Mark all {n} episodes of the season',
  },
  'season_all_watched': {
    'ru': 'Все вышедшие серии сезона уже отмечены',
    'en': 'All aired episodes of the season are already marked',
  },
  'season_rewatch_title': {
    'ru': 'Отметить весь сезон {n} ещё раз?',
    'en': 'Mark whole season {n} watched again?',
  },
  'season_rewatch_sub': {
    'ru': 'Повторный просмотр всех {n} серий сезона',
    'en': 'Rewatch all {n} episodes of the season',
  },
  'season_rewatched': {
    'ru': 'Сезон отмечен ещё раз ({c} серий)',
    'en': 'Season marked again ({c} episodes)',
  },
  'episode_mark_when': {
    'ru': 'Когда вы посмотрели серию?',
    'en': 'When did you watch this episode?',
  },
  'share': {'ru': 'Поделиться', 'en': 'Share'},
  'share_want_to_watch': {'ru': 'Хочу посмотреть', 'en': 'Want to watch'},
  'share_card_title': {'ru': 'Поделиться карточкой', 'en': 'Share a card'},
  'share_style_poster': {'ru': 'Афиша', 'en': 'Poster'},
  'share_style_ticket': {'ru': 'Билет', 'en': 'Ticket'},
  'share_style_story': {'ru': 'Сторис', 'en': 'Story'},
  'share_style_quiet': {'ru': 'Тихая', 'en': 'Quiet'},
  'share_texture_frame': {'ru': 'Кадр', 'en': 'Film still'},
  'share_texture_film': {'ru': 'Плёнка', 'en': 'Film strip'},
  'share_texture_letters': {'ru': 'Буквы', 'en': 'Lettering'},
  'share_texture_title': {'ru': 'Чем занят фон', 'en': 'Background'},
  'share_hint_size': {
    'ru': 'Сохранится в PNG {w} px по ширине',
    'en': 'Saves as PNG, {w} px wide',
  },
  'share_hint_texture': {
    'ru': 'Удержание на стиле — выбрать фон',
    'en': 'Hold a style to pick its background',
  },
  'grid_share': {'ru': 'Поделиться сеткой', 'en': 'Share the grid'},
  'grid_sheet_title': {'ru': 'Сетка оценок', 'en': 'Ratings grid'},
  'grid_series': {'ru': 'Сериал', 'en': 'Series'},
  'grid_seasons_one': {'ru': '{n} сезон', 'en': '{n} season'},
  'grid_seasons_few': {'ru': '{n} сезона', 'en': '{n} seasons'},
  'grid_seasons_many': {'ru': '{n} сезонов', 'en': '{n} seasons'},
  'grid_watched_of': {
    'ru': 'Просмотрено {a} из {n}',
    'en': '{a} of {n} watched',
  },
  'grid_my_average': {'ru': 'Моя средняя', 'en': 'My average'},
  'grid_my_scores': {'ru': 'Мои оценки', 'en': 'My ratings'},
  'grid_step_masterpiece': {'ru': 'Шедевр', 'en': 'Masterpiece'},
  'grid_step_great': {'ru': 'Отлично', 'en': 'Great'},
  'grid_step_good': {'ru': 'Хорошо', 'en': 'Good'},
  'grid_step_fine': {'ru': 'Неплохо', 'en': 'Decent'},
  'grid_step_mixed': {'ru': 'Средне', 'en': 'So-so'},
  'grid_step_poor': {'ru': 'Провал', 'en': 'Flop'},
  'grid_unwatched': {'ru': 'Не видел', 'en': 'Not seen'},
  'grid_unrated': {'ru': 'Без оценки', 'en': 'No rating'},
  'grid_numbers': {'ru': 'Числа в клетках', 'en': 'Numbers in cells'},
  'share_ticket_watched': {'ru': 'Просмотрено', 'en': 'Watched'},
  'share_ticket_planned': {'ru': 'В планах', 'en': 'Planned'},
  'share_field_score': {'ru': 'Оценка', 'en': 'Rating'},
  'share_field_date': {'ru': 'Дата', 'en': 'Date'},
  'share_field_view': {'ru': 'Просмотр', 'en': 'View'},
  'share_view_nth': {'ru': '{n}-й просмотр', 'en': 'view #{n}'},
  'share_view_short': {'ru': '{n}-й', 'en': '#{n}'},
  'share_in_list': {'ru': 'В списке', 'en': 'In list'},
  'share_my_score': {'ru': 'Моя оценка', 'en': 'My rating'},
  'share_failed': {
    'ru': 'Не получилось собрать картинку',
    'en': 'Could not build the image',
  },
  'delete_from_base': {'ru': 'Удалить из базы', 'en': 'Delete from library'},
  'delete_from_base_confirm': {
    'ru':
        '«{title}» и вся история просмотров, оценки и даты по нему будут удалены НАВСЕГДА. Вернуть можно только сразу — кнопкой «Отменить». После этого восстановить уже не получится.',
    'en':
        '"{title}" and its entire watch history, ratings and dates will be deleted PERMANENTLY. The only way back is the "Undo" button right after — after that it cannot be restored.',
  },
  'deleted_from_base': {'ru': 'Удалено из базы', 'en': 'Deleted from library'},
  'delete_from_base_n': {
    'ru':
        'Выбранное ({n}) и вся история просмотров, оценки и даты по нему будут удалены НАВСЕГДА. Вернуть можно только сразу — кнопкой «Отменить». После этого восстановить уже не получится.',
    'en':
        'The selected ({n}) and their entire watch history, ratings and dates will be deleted PERMANENTLY. The only way back is the "Undo" button right after — after that it cannot be restored.',
  },
  'deleted_n_from_base': {
    'ru': 'Удалено из базы: {n}',
    'en': 'Deleted from library: {n}',
  },
  'import_tracker': {
    'ru': 'Импорт из трекера (CSV)',
    'en': 'Import from tracker (CSV)',
  },
  'import_tracker_sub': {
    'ru': 'Letterboxd, IMDb и другие — файл .csv',
    'en': 'Letterboxd, IMDb and others — .csv file',
  },
  'import_tracker_ok': {
    'ru': 'Импортировано: +{a}, обновлено {u}',
    'en': 'Imported: +{a}, updated {u}',
  },
  'import_tracker_fail': {
    'ru': 'Не удалось прочитать файл',
    'en': 'Could not read the file',
  },
  'wrapped_title': {'ru': 'Кинокод года', 'en': 'Year in review'},
  'wrapped_open': {'ru': 'Кинокод {year}', 'en': 'Year in review {year}'},
  'wrapped_open_sub': {
    'ru': 'Твой год в кино — красиво и можно поделиться',
    'en': 'Your movie year — shareable recap',
  },
  'wrapped_empty': {
    'ru': 'За этот год ещё нет отметок',
    'en': 'Nothing marked this year yet',
  },
  'wrapped_watched': {
    'ru': '{m} фильмов · {e} серий',
    'en': '{m} movies · {e} episodes',
  },
  'wrapped_more': {
    'ru': 'На {n} больше, чем годом ранее',
    'en': '{n} more than last year',
  },
  'wrapped_less': {
    'ru': 'На {n} меньше, чем годом ранее',
    'en': '{n} fewer than last year',
  },
  'wrapped_hours': {'ru': 'часов у экрана', 'en': 'hours watched'},
  'wrapped_avg': {'ru': 'средняя оценка', 'en': 'average score'},
  'wrapped_busiest': {'ru': 'Самый активный месяц', 'en': 'Busiest month'},
  'wrapped_top_genres': {'ru': 'Топ жанры года', 'en': 'Top genres'},
  'wrapped_mood': {'ru': 'Эмоция года', 'en': 'Mood of the year'},
  'wrapped_movie': {'ru': 'Фильм года', 'en': 'Movie of the year'},
  'wrapped_series': {'ru': 'Сериал года', 'en': 'Series of the year'},
  'stat_ratings_by_year': {
    'ru': 'Оценки по годам выхода',
    'en': 'Ratings by release year',
  },
  'stat_my_ratings_by_year': {
    'ru': 'Мои оценки по годам просмотра',
    'en': 'My ratings by year watched',
  },
  'stat_wy_best': {
    'ru': 'Щедрее всего оценивали в {y} ({s})',
    'en': 'Most generous in {y} ({s})',
  },
  'stat_wy_worst': {
    'ru': 'Строже всего — в {y} ({s})',
    'en': 'Harshest in {y} ({s})',
  },
  'stat_wy_trend_up': {
    'ru': 'Со временем вы оцениваете кино добрее — средний балл растёт.',
    'en': 'Over time you rate films more kindly — your average is rising.',
  },
  'stat_wy_trend_down': {
    'ru': 'Со временем вы оцениваете строже — средний балл снижается.',
    'en': 'Over time you rate more harshly — your average is dropping.',
  },
  'stat_wy_trend_flat': {
    'ru': 'Ваши оценки стабильны из года в год — вкус устоялся.',
    'en': 'Your ratings are steady year to year — a settled taste.',
  },
  'stat_ry_best': {
    'ru': 'Выше всех — фильмы {y} года ({s})',
    'en': 'Highest — {y} films ({s})',
  },
  'stat_ry_worst': {
    'ru': 'Ниже всех — {y} года ({s})',
    'en': 'Lowest — {y} ({s})',
  },
  'stat_ry_trend_up': {
    'ru':
        'Чем новее фильм — тем выше вы его оцениваете. Современное кино заходит вам больше классики.',
    'en':
        'The newer the film, the higher you rate it — modern cinema wins over classics for you.',
  },
  'stat_ry_trend_down': {
    'ru':
        'Чем новее фильм — тем ниже оценка. Классику вы цените заметно выше нового кино.',
    'en':
        'The newer the film, the lower the score — you value the classics over modern films.',
  },
  'stat_ry_trend_flat': {
    'ru':
        'Старое и новое кино вы оцениваете примерно одинаково — год выхода на оценку почти не влияет.',
    'en':
        'You rate old and new films about the same — release year barely affects your score.',
  },
  'watched_movies': {'ru': 'Просмотренные фильмы', 'en': 'Watched movies'},
  'watched_series': {'ru': 'Просмотренные сериалы', 'en': 'Watched series'},
  'auto_backup': {'ru': 'Автобэкап', 'en': 'Auto backup'},
  'auto_backup_sub': {
    'ru': 'Локальные копии в выбранную папку',
    'en': 'Local copies to a chosen folder',
  },
  'auto_backup_hint': {
    'ru':
        'Приложение само сохраняет копию библиотеки в выбранную папку. Копии переживают удаление приложения — это защита от потери данных. Хранятся последние 20 копий.',
    'en':
        'The app saves a copy of your library to the chosen folder. Copies survive uninstall — a safety net. Last 20 copies are kept.',
  },
  'auto_backup_enable': {
    'ru': 'Включить автобэкап',
    'en': 'Enable auto backup',
  },
  'auto_backup_folder': {'ru': 'Папка', 'en': 'Folder'},
  'auto_backup_no_folder': {'ru': 'Не выбрана', 'en': 'Not selected'},
  'auto_backup_need_folder': {
    'ru': 'Сначала выберите папку и выдайте доступ',
    'en': 'Choose a folder and grant access first',
  },
  'auto_backup_not_writable': {
    'ru': 'В эту папку нельзя писать — выберите другую',
    'en': 'This folder is not writable — pick another',
  },
  'auto_backup_when': {'ru': 'Когда сохранять', 'en': 'When to save'},
  'auto_backup_on_change': {'ru': 'При изменениях', 'en': 'On changes'},
  'auto_backup_on_change_sub': {
    'ru': 'Через полминуты после правок, не чаще раза в 10 минут',
    'en': 'Half a minute after edits, at most once per 10 minutes',
  },
  'auto_backup_daily': {'ru': 'Раз в день', 'en': 'Once a day'},
  'auto_backup_daily_sub': {
    'ru': 'Проверяется при запуске приложения',
    'en': 'Checked on app launch',
  },
  'auto_backup_now': {'ru': 'Создать копию сейчас', 'en': 'Back up now'},
  'auto_backup_done': {'ru': 'Копия сохранена', 'en': 'Backup saved'},
  'auto_backup_failed': {
    'ru': 'Не удалось сохранить копию',
    'en': 'Backup failed',
  },
  'auto_backup_never': {'ru': 'Копий ещё не было', 'en': 'No backups yet'},
  'auto_backup_last': {
    'ru': 'Последняя копия: {when}',
    'en': 'Last backup: {when}',
  },
  'restore_title': {
    'ru': 'Восстановить из копии',
    'en': 'Restore from a backup',
  },
  'restore_hint': {
    'ru': 'Выбери копию из папки — данные вернутся в приложение.',
    'en': 'Pick a backup from the folder to bring your data back.',
  },
  'restore_none': {
    'ru': 'В папке нет копий',
    'en': 'No backups in this folder',
  },
  'restore_btn': {'ru': 'Восстановить', 'en': 'Restore'},
  'restore_confirm_title': {'ru': 'Восстановить?', 'en': 'Restore?'},
  'restore_confirm_body': {
    'ru': 'Данные из копии от {when} будут добавлены в библиотеку.',
    'en': 'Data from the {when} backup will be added to your library.',
  },
  'restore_done': {
    'ru': 'Восстановлено из копии',
    'en': 'Restored from backup',
  },
  'restore_done_n': {
    'ru': 'Восстановлено • {n} фильмов',
    'en': 'Restored • {n} movies',
  },
  'restore_failed': {
    'ru': 'Не удалось восстановить копию',
    'en': "Couldn't restore the backup",
  },
  'restore_found_title': {'ru': 'Найдены копии', 'en': 'Backups found'},
  'restore_found_body': {
    'ru': 'В папке {n} копий. Восстановить последнюю (от {when})?',
    'en': 'This folder has {n} backups. Restore the latest ({when})?',
  },
  'choose': {'ru': 'Выбрать', 'en': 'Choose'},
  'mark_finished': {'ru': 'Досмотрел сериал', 'en': 'Finished the series'},
  'finished_removed': {
    'ru': 'Убрано из «Сейчас смотрю»',
    'en': 'Removed from Now Watching',
  },
  'now_watching_hint': {
    'ru': 'Удержание — «Досмотрел»',
    'en': 'Long-press to mark finished',
  },
  'episode_rewatch_when': {
    'ru': 'Когда вы пересмотрели серию?',
    'en': 'When did you rewatch this episode?',
  },
  'season_clear_all': {'ru': 'Снять все просмотры', 'en': 'Remove all watches'},
  'season_cleared': {
    'ru': 'Просмотры сезона сняты',
    'en': 'Season watches removed',
  },
  'extra_episodes_removed': {
    'ru': 'Убрано лишних серий: {n}',
    'en': 'Removed {n} extra episodes',
  },
  'ep_watched_n': {'ru': 'Просмотров: {n}', 'en': 'Watches: {n}'},
  'rewatch_removed': {'ru': 'Повтор убран', 'en': 'Rewatch removed'},
  'season_progress': {'ru': 'Сезон {s}: {n}/{m}', 'en': 'Season {s}: {n}/{m}'},
  'episode': {'ru': 'Серия', 'en': 'Episode'},
  'rate_short': {'ru': 'Оценить', 'en': 'Rate'},
  'episode_score': {'ru': 'Оценка серии', 'en': 'Episode rating'},
  'rate_after_watch_ep': {
    'ru': 'Отметьте просмотр серии, чтобы её оценить',
    'en': 'Mark the episode watched to rate it',
  },
  'clear_all_checks': {'ru': 'Снять просмотр', 'en': 'Unmark watched'},
  'reset_to_one': {'ru': 'Вернуть один просмотр', 'en': 'Keep a single watch'},
  'remove_one_watch': {'ru': 'Убрать просмотр', 'en': 'Remove one watch'},
  'edit_watch_date': {
    'ru': 'Изменить дату и время',
    'en': 'Change date & time',
  },
  'set_unknown_date': {'ru': 'Дата: неизвестно', 'en': 'Date: unknown'},
  'marked_unknown': {
    'ru': 'Отмечено без даты («Неизвестно»)',
    'en': 'Marked without a date (“Unknown”)',
  },
  'enter_score': {'ru': 'Введите оценку', 'en': 'Enter your score'},
  'collection': {'ru': 'Части франшизы', 'en': 'Franchise'},
  'search_local_empty': {
    'ru': 'В вашей библиотеке ничего не найдено по «{q}».',
    'en': 'Nothing in your library for “{q}”.',
  },
  'search_all_db': {
    'ru': 'Искать по всей базе',
    'en': 'Search the whole database',
  },
  'edit': {'ru': 'Изменить', 'en': 'Edit'},
  'my_review': {'ru': 'Моя рецензия', 'en': 'My review'},
  'write_review': {'ru': 'Написать рецензию', 'en': 'Write a review'},
  'filters': {'ru': 'Фильтры', 'en': 'Filters'},
  'filter_genres': {'ru': 'Жанры', 'en': 'Genres'},
  'filter_actor': {'ru': 'Актёр', 'en': 'Actor'},
  'filter_actor_pick': {'ru': 'Выбрать актёра', 'en': 'Choose an actor'},
  'actor_search_title': {'ru': 'Поиск актёра', 'en': 'Find an actor'},
  'actor_search_hint': {'ru': 'Имя актёра', 'en': 'Actor name'},
  'actor_search_start': {
    'ru': 'Введите хотя бы две буквы',
    'en': 'Type at least two letters',
  },
  'actor_search_none': {'ru': 'Никого не нашлось', 'en': 'No one found'},
  'actor_no_credits': {
    'ru': 'У него нет ролей в базе TMDB',
    'en': 'TMDB lists no roles for them',
  },
  'filter_genres_loading': {
    'ru': 'Жанры подгружаются в фоне — открой пару карточек или зайди позже.',
    'en':
        'Genres load in the background — open a few cards or come back later.',
  },
  'update_available': {'ru': 'Доступно обновление', 'en': 'Update available'},
  'update_new_version': {'ru': 'Новая версия {v}', 'en': 'New version {v}'},
  'update_current_version': {'ru': 'У вас {v}', 'en': 'You have {v}'},
  'update_now': {'ru': 'Обновить', 'en': 'Update'},
  'update_later': {'ru': 'Позже', 'en': 'Later'},
  'update_downloading': {'ru': 'Скачивание… {p}%', 'en': 'Downloading… {p}%'},
  'update_installing': {'ru': 'Запуск установки…', 'en': 'Starting install…'},
  'update_open_github': {'ru': 'Открыть на GitHub', 'en': 'Open on GitHub'},
  'update_failed': {
    'ru': 'Не удалось скачать. Откройте релиз вручную.',
    'en': 'Download failed. Open the release manually.',
  },
  'update_whats_new': {'ru': 'Что нового', 'en': "What's new"},
  'check_updates': {'ru': 'Проверить обновления', 'en': 'Check for updates'},
  'check_updates_sub': {
    'ru': 'Скачать новую версию с GitHub',
    'en': 'Download the latest version from GitHub',
  },
  'up_to_date': {
    'ru': 'У вас последняя версия',
    'en': "You're on the latest version",
  },
  'checking_updates': {
    'ru': 'Проверяю обновления…',
    'en': 'Checking for updates…',
  },
  'update_check_failed': {
    'ru': 'Не удалось проверить обновления',
    'en': 'Could not check for updates',
  },
  'sync_title': {'ru': 'Синхронизация', 'en': 'Sync'},
  'sync_webdav': {'ru': 'Синхронизация (WebDAV)', 'en': 'Sync (WebDAV)'},
  'sync_webdav_sub': {
    'ru': 'Между устройствами через ваш облачный диск',
    'en': 'Between devices via your cloud drive',
  },
  'sync_intro': {
    'ru':
        'Двусторонняя синхронизация через WebDAV (Nextcloud, Яндекс.Диск, ownCloud). Данные на вашем сервере, ничего добавленного не теряется.',
    'en':
        'Two-way sync via WebDAV (Nextcloud, Yandex.Disk, ownCloud). Data stays on your server; nothing added is lost.',
  },
  'sync_url': {'ru': 'Адрес WebDAV', 'en': 'WebDAV URL'},
  'sync_url_hint': {
    'ru': 'https://облако.домен/remote.php/dav/files/user/',
    'en': 'https://cloud.example/remote.php/dav/files/user/',
  },
  'sync_user': {'ru': 'Логин', 'en': 'Username'},
  'sync_pass': {
    'ru': 'Пароль (или пароль приложения)',
    'en': 'Password (or app password)',
  },
  'sync_connect': {'ru': 'Подключить', 'en': 'Connect'},
  'sync_connected': {'ru': 'Подключено', 'en': 'Connected'},
  'sync_connect_failed': {
    'ru': 'Не удалось подключиться. Проверьте адрес и данные.',
    'en': 'Connection failed. Check URL and credentials.',
  },
  'sync_now': {'ru': 'Синхронизировать сейчас', 'en': 'Sync now'},
  'sync_done': {
    'ru': 'Синхронизировано (+{a}, объединено {m})',
    'en': 'Synced (+{a}, merged {m})',
  },
  'sync_no_changes': {'ru': 'Всё уже синхронно', 'en': 'Already up to date'},
  'sync_error': {'ru': 'Ошибка синхронизации', 'en': 'Sync failed'},
  'sync_auto': {'ru': 'Авто-синхронизация', 'en': 'Auto-sync'},
  'sync_auto_sub': {
    'ru': 'Синхронизировать при запуске приложения',
    'en': 'Sync on app start',
  },
  'sync_forget': {'ru': 'Отключить', 'en': 'Disconnect'},
  'sync_last': {'ru': 'Последний синк: {t}', 'en': 'Last sync: {t}'},
  'sync_never': {'ru': 'Ещё не синхронизировано', 'en': 'Not synced yet'},
  'seq_mode': {
    'ru': 'Отмечать серии по порядку',
    'en': 'Mark episodes in order',
  },
  'seq_mode_sub': {
    'ru': 'Отметил серию: отмечаются и все до неё',
    'en': 'Marking an episode also marks every episode before it',
  },
  'unmark_seq': {
    'ru': 'Снимать серии по порядку',
    'en': 'Unmark episodes in order',
  },
  'unmark_seq_sub': {
    'ru': 'Снял серию: снимаются и все после неё',
    'en': 'Unmarking an episode also clears every episode after it',
  },
  'unmark_cascade_ep': {
    'ru':
        'Серии снимаются по порядку: вместе с этой уйдут и все после неё, {eps}. Их даты, оценки и дневник пропадут.',
    'en':
        'Episodes are unmarked in order: everything after this one goes too, {eps}. Their dates, ratings and diary entries will be lost.',
  },
  'unmark_cascade_season': {
    'ru':
        'Серии снимаются по порядку: вместе с сезоном уйдут и сезоны после него, {eps}.',
    'en':
        'Episodes are unmarked in order: the seasons after this one go too, {eps}.',
  },
  'unmark_cascade_hint': {
    'ru': 'Это настраивается: «{page}» → «{row}».',
    'en': 'You can change this in Settings: {page} → {row}.',
  },

  // ------------------------------ Брошено ------------------------------
  'dropped': {'ru': 'Брошено', 'en': 'Dropped'},
  'mark_dropped': {'ru': 'Бросить', 'en': 'Drop'},
  'in_dropped': {'ru': 'Брошено', 'en': 'Dropped'},
  'drawer_dropped': {'ru': 'Брошено', 'en': 'Dropped'},
  'dropped_empty': {
    'ru': 'Здесь будут фильмы и сериалы, которые вы бросили',
    'en': 'Movies and series you dropped will appear here',
  },
  'dropped_movies': {'ru': 'Фильмы', 'en': 'Movies'},
  'dropped_series': {'ru': 'Сериалы', 'en': 'Series'},
  'dropped_count': {'ru': 'Брошено: {n}', 'en': 'Dropped: {n}'},

  // --------------------- Уведомления о новых сериях ---------------------
  'notif_new_episodes_sub': {
    'ru': 'Уведомлять о выходе новых серий сериалов, которые смотрю',
    'en': 'Notify when new episodes of series I watch are released',
  },
  'notif_inapp': {'ru': 'Баннер в приложении', 'en': 'In-app banner'},
  'notif_inapp_sub': {
    'ru': 'Показывать новые серии баннером внутри приложения',
    'en': 'Show new episodes as a banner inside the app',
  },
  'notif_push': {'ru': 'Пуш-уведомления', 'en': 'Push notifications'},
  'notif_push_sub': {
    'ru': 'Системные уведомления о новых сериях. По умолчанию выключены',
    'en': 'System notifications for new episodes. Off by default',
  },
  'notif_channel_name': {'ru': 'Новые серии', 'en': 'New episodes'},
  'notif_new_ep_title': {'ru': 'Вышла новая серия', 'en': 'New episode out'},
  'notif_mark_watched': {'ru': 'Отметить просмотренной', 'en': 'Mark watched'},
  'notif_new_ep_body': {
    'ru': '{title}: серия {ep} уже вышла',
    'en': '{title}: episode {ep} is out',
  },
  'new_episodes_n': {'ru': '{n} новых серий', 'en': '{n} new episodes'},
  'notif_test': {'ru': 'Показать пример', 'en': 'Show a sample'},
  'notif_test_sub': {
    'ru': 'Проверить, как выглядит уведомление',
    'en': 'Preview how the notification looks',
  },
  'close': {'ru': 'Закрыть', 'en': 'Close'},
  'kp_limit_hit': {
    'ru':
        'Лимит ПоискКино на сегодня исчерпан (200 запросов/сутки). '
        'Постеры и поиск дозагрузятся позже.',
    'en':
        'PoiskKino daily limit reached (200 requests/day). '
        'Posters and search will resume later.',
  },
  'kp_limit_switch': {'ru': 'На TMDB', 'en': 'Use TMDB'},

  // --- Импорт из TV Time ---
  'tvtime_title': {'ru': 'Импорт из TV Time', 'en': 'Import from TV Time'},
  'tvtime_settings_sub': {
    'ru': 'Перенести фильмы, сериалы и просмотры',
    'en': 'Move movies, series and watch history',
  },
  'tvtime_headline': {
    'ru': 'Перенеси свою историю из TV Time',
    'en': 'Bring your history from TV Time',
  },
  'tvtime_sub': {
    'ru':
        'TV Time закрывается 15 июля 2026 — забери свою библиотеку в Kadr: '
        'фильмы, сериалы и все просмотры с датами.',
    'en':
        'TV Time shuts down on July 15, 2026 — move your library to Kadr: '
        'movies, series and every watch with dates.',
  },
  'tvtime_what_movies': {
    'ru': 'Фильмы: просмотрено, оценки, «буду смотреть»',
    'en': 'Movies: watched, ratings, watchlist',
  },
  'tvtime_what_series': {
    'ru': 'Сериалы и все серии — с датами просмотра',
    'en': 'Series and every episode — with watch dates',
  },
  'tvtime_what_ratings': {
    'ru': 'Оценки из реакций-эмоций',
    'en': 'Ratings from your emotion reactions',
  },
  'tvtime_what_watchlist': {
    'ru': 'Список «Буду смотреть»',
    'en': 'Your watchlist',
  },
  'tvtime_what_lists': {'ru': 'Свои списки', 'en': 'Your custom lists'},
  'tvtime_how': {
    'ru':
        'Как получить файл: в TV Time → Настройки → Аккаунт → «Скачать мои '
        'данные» (GDPR). На почту придёт gdpr-data.zip — выбери его здесь.',
    'en':
        'How to get the file: in TV Time → Settings → Account → “Download my '
        'data” (GDPR). You’ll get gdpr-data.zip by email — pick it here.',
  },
  'tvtime_pick': {'ru': 'Выбрать gdpr-data.zip', 'en': 'Choose gdpr-data.zip'},
  'tvtime_st_unzip': {
    'ru': 'Распаковываю архив…',
    'en': 'Unpacking the archive…',
  },
  'tvtime_st_read': {
    'ru': 'Читаю фильмы и сериалы…',
    'en': 'Reading movies and series…',
  },
  'tvtime_st_import': {
    'ru': 'Переношу в библиотеку…',
    'en': 'Adding to your library…',
  },
  'tvtime_st_finish': {'ru': 'Почти готово…', 'en': 'Almost done…'},
  'tvtime_done_title': {'ru': 'Готово!', 'en': 'All set!'},
  'tvtime_done_sub': {
    'ru': 'Библиотека перенесена. Постеры подтянутся сами.',
    'en': 'Your library is imported. Posters will load automatically.',
  },
  'tvtime_stat_movies': {'ru': 'Фильмов', 'en': 'Movies'},
  'tvtime_stat_series': {'ru': 'Сериалов', 'en': 'Series'},
  'tvtime_stat_episodes': {'ru': 'Просмотров серий', 'en': 'Episode watches'},
  'tvtime_stat_rated': {'ru': 'С оценкой', 'en': 'Rated'},
  'tvtime_posters_note': {
    'ru':
        'Постеры, названия на твоём языке и детали подтягиваются в фоне по мере '
        'лимита TMDB.',
    'en':
        'Posters, localized titles and details load in the background within '
        'your TMDB limit.',
  },
  'tvtime_continue': {'ru': 'Продолжить', 'en': 'Continue'},
  'tvtime_error': {'ru': 'Не удалось импортировать', 'en': 'Import failed'},
  'tvtime_error_sub': {
    'ru': 'Проверь, что выбран gdpr-data.zip из экспорта TV Time.',
    'en': 'Make sure you picked gdpr-data.zip from your TV Time export.',
  },
  'tvtime_retry': {'ru': 'Попробовать снова', 'en': 'Try again'},

  // --- Онбординг: перенос из TV Time ---
  'ob5_title': {'ru': 'Пришёл из TV Time?', 'en': 'Coming from TV Time?'},
  'ob5_sub': {
    'ru':
        'Перенеси свою историю просмотров за пару касаний — фильмы, сериалы и '
        'даты.',
    'en':
        'Bring your watch history in a couple of taps — movies, series and '
        'dates.',
  },

  // --- Вход без ключа TMDB ---
  'tmdb_key_skip': {'ru': 'Войти без ключа', 'en': 'Continue without a key'},
  'tmdb_skip_title': {
    'ru': 'Войти без ключа TMDB?',
    'en': 'Enter without a TMDB key?',
  },
  'tmdb_skip_body': {
    'ru':
        'Без ключа не будет постеров, поиска и деталей — приложение почти '
        'пустое. Импорт из TV Time и ручные записи работают. Ключ можно '
        'добавить позже в Настройках.',
    'en':
        'Without a key there are no posters, search or details — the app is '
        'nearly empty. TV Time import and manual entries still work. You can '
        'add a key later in Settings.',
  },
  'tmdb_skip_confirm': {'ru': 'Всё равно войти', 'en': 'Enter anyway'},

  // --- Скробблинг Plex/Jellyfin ---
  'scrobble_title': {'ru': 'Скробблинг', 'en': 'Scrobbling'},
  'scrobble_settings_sub': {
    'ru': 'Авто-отметка из Plex, Jellyfin, Kodi',
    'en': 'Auto-log from Plex, Jellyfin, Kodi',
  },
  'scrobble_need_account': {'ru': 'Нужен аккаунт', 'en': 'Account required'},
  'scrobble_need_account_sub': {
    'ru':
        'Скробблинг привязывает просмотры к твоему аккаунту. Войди, чтобы '
        'включить.',
    'en': 'Scrobbling links watches to your account. Log in to enable it.',
  },
  'scrobble_intro': {
    'ru':
        'Смотри в Plex, Jellyfin или Kodi — Kadr сам отметит серии и фильмы '
        'просмотренными, с датой. Настрой вебхук один раз.',
    'en':
        'Watch in Plex, Jellyfin or Kodi — Kadr marks episodes and movies '
        'watched automatically, with dates. Set up the webhook once.',
  },
  'scrobble_enable': {'ru': 'Включить скробблинг', 'en': 'Enable scrobbling'},
  'scrobble_enable_sub': {
    'ru': 'Забирать просмотры при открытии приложения',
    'en': 'Fetch watches when the app opens',
  },
  'scrobble_url_label': {'ru': 'Твой адрес вебхука', 'en': 'Your webhook URL'},
  'scrobble_url_error': {
    'ru': 'Не удалось получить адрес — зайди позже',
    'en': 'Could not load the URL — try again later',
  },
  'scrobble_copy': {'ru': 'Скопировать', 'en': 'Copy'},
  'scrobble_copied': {'ru': 'Адрес скопирован', 'en': 'URL copied'},
  'scrobble_plex_steps': {
    'ru':
        'Настройки Plex → Аккаунт → Webhooks → Add Webhook → вставь адрес '
        'выше. Требуется Plex Pass.',
    'en':
        'Plex Settings → Account → Webhooks → Add Webhook → paste the URL '
        'above. Plex Pass required.',
  },
  'scrobble_jellyfin_steps': {
    'ru':
        'Установи плагин Webhook → Add Generic Destination → вставь адрес, '
        'включи события Playback Stop и Item Marked Played, для Episodes и '
        'Movies.',
    'en':
        'Install the Webhook plugin → Add Generic Destination → paste the '
        'URL, enable Playback Stop and Item Marked Played, for Episodes and '
        'Movies.',
  },
  'scrobble_check_now': {'ru': 'Проверить сейчас', 'en': 'Check now'},
  'scrobble_checked': {
    'ru': 'Применено просмотров: {n}',
    'en': 'Applied {n} watches',
  },
  'scrobble_check_fail': {'ru': 'Не удалось проверить', 'en': 'Check failed'},

  // --- Дневник просмотров ---
  'diary_settings_title': {'ru': 'Дневник просмотров', 'en': 'Watch diary'},
  'diary_settings_sub': {
    'ru': 'Значок дневника у просмотров в ленте «Просмотрено»',
    'en': 'A diary icon on watches in the Watched feed',
  },
  'diary_title': {'ru': 'Дневник просмотра', 'en': 'Diary entry'},
  'diary_mood': {'ru': 'Настроение', 'en': 'Mood'},
  'diary_where': {'ru': 'Где', 'en': 'Where'},
  'diary_place_home': {'ru': 'Дом', 'en': 'Home'},
  'diary_place_cinema': {'ru': 'Кино', 'en': 'Cinema'},
  'diary_place_guest': {'ru': 'В гостях', 'en': 'At a friend’s'},
  'diary_place_trip': {'ru': 'Поездка', 'en': 'Trip'},
  'diary_with': {'ru': 'С кем', 'en': 'With whom'},
  'diary_with_hint': {'ru': 'Имя или ник', 'en': 'Name or nickname'},
  'diary_photo': {'ru': 'Фото', 'en': 'Photo'},
  'diary_photo_add': {'ru': 'Добавить фото', 'en': 'Add a photo'},
  'diary_note': {'ru': 'Заметка', 'en': 'Note'},
  'diary_note_hint': {
    'ru': 'Пара слов об этом просмотре…',
    'en': 'A few words about this watch…',
  },
  // Справочники дневника: эмоции, люди, места
  'diary_emotions': {'ru': 'Эмоции', 'en': 'Emotions'},
  'diary_all_n': {'ru': 'Все {n}', 'en': 'All {n}'},
  'diary_all_people': {'ru': 'Все люди', 'en': 'All people'},
  'diary_my_places': {'ru': 'Мои места', 'en': 'My places'},
  'diary_new_person': {'ru': 'Новый', 'en': 'New'},
  'diary_add_place': {'ru': 'Место', 'en': 'Place'},
  'emo_search': {
    'ru': 'Найти или написать свою',
    'en': 'Find or write your own',
  },
  'emo_selected_n': {'ru': 'Выбрано · {n}', 'en': 'Selected · {n}'},
  'emo_none': {'ru': 'Пока ничего', 'en': 'Nothing yet'},
  'emo_mine': {'ru': 'Свои', 'en': 'Mine'},
  'emo_add': {'ru': 'Своя', 'en': 'Custom'},
  'done_n': {'ru': 'Готово · {n}', 'en': 'Done · {n}'},
  'emo_new_title': {'ru': 'Своя эмоция', 'en': 'Custom emotion'},
  'emo_new_emoji': {'ru': 'Эмодзи', 'en': 'Emoji'},
  'emo_new_label': {'ru': 'Слово', 'en': 'Word'},
  'emo_new_from': {
    'ru': 'Сделать «{q}» своей эмоцией',
    'en': 'Make “{q}” your own emotion',
  },
  'emo_delete': {'ru': 'Удалить эмоцию', 'en': 'Delete emotion'},
  'emo_taken': {
    'ru': 'Такая эмоция уже есть',
    'en': 'This emotion already exists',
  },
  'people_title': {'ru': 'С кем смотрел', 'en': 'Watched with'},
  'people_search': {'ru': 'Найти или добавить', 'en': 'Find or add'},
  'people_add_named': {'ru': 'Добавить «{q}»', 'en': 'Add “{q}”'},
  'people_link_q': {
    'ru': '{friend} теперь у тебя в друзьях. Это {name} из дневника?',
    'en': '{friend} is now your friend. Is this {name} from your diary?',
  },
  'people_link_yes': {'ru': 'Да, связать', 'en': 'Yes, link'},
  'people_link_no': {'ru': 'Другой человек', 'en': 'Someone else'},
  'people_together_one': {
    'ru': '{n} просмотр вместе',
    'en': '{n} watch together',
  },
  'people_together_few': {
    'ru': '{n} просмотра вместе',
    'en': '{n} watches together',
  },
  'people_together_many': {
    'ru': '{n} просмотров вместе',
    'en': '{n} watches together',
  },
  'people_never': {'ru': 'Пока не смотрели', 'en': 'No watches yet'},
  'person_new': {'ru': 'Новый человек', 'en': 'New person'},
  'person_edit': {'ru': 'Человек', 'en': 'Person'},
  'person_name': {'ru': 'Имя', 'en': 'Name'},
  'person_color': {'ru': 'Цвет', 'en': 'Colour'},
  'person_friend': {'ru': 'Друг в Kadr', 'en': 'Friend on Kadr'},
  'person_not_friend': {'ru': 'Не в Kadr', 'en': 'Not on Kadr'},
  'person_delete': {'ru': 'Удалить человека', 'en': 'Delete person'},
  'person_deleted': {
    'ru': '{name} убран из справочника',
    'en': '{name} removed from your people',
  },
  'place_new': {'ru': 'Новое место', 'en': 'New place'},
  'place_edit': {'ru': 'Место', 'en': 'Place'},
  'place_name': {'ru': 'Название', 'en': 'Name'},
  'place_icon': {'ru': 'Значок', 'en': 'Icon'},
  'place_preview': {'ru': 'В дневнике', 'en': 'In the diary'},
  'place_delete': {'ru': 'Удалить место', 'en': 'Delete place'},
  'place_builtin': {'ru': 'Стандартное', 'en': 'Built-in'},
  'place_views_one': {'ru': '{n} просмотр', 'en': '{n} watch'},
  'place_views_few': {'ru': '{n} просмотра', 'en': '{n} watches'},
  'place_views_many': {'ru': '{n} просмотров', 'en': '{n} watches'},
  'place_never': {'ru': 'Пока без просмотров', 'en': 'No watches yet'},
  'icon_search': {'ru': 'Найти значок', 'en': 'Find an icon'},
  'icon_for_places': {'ru': 'Для мест', 'en': 'For places'},
  'icon_all_n': {'ru': 'Все значки · {n}', 'en': 'All icons · {n}'},
  'icon_found_n': {'ru': 'Нашлось · {n}', 'en': 'Found · {n}'},
  'icon_none': {'ru': 'Ничего не нашлось', 'en': 'Nothing found'},
  'stat_diary': {'ru': 'Дневник', 'en': 'Diary'},
  'stat_diary_notes_n': {'ru': 'Заметок: {n}', 'en': '{n} notes'},
  'stat_diary_shortest': {'ru': 'Самая короткая', 'en': 'Shortest'},
  'stat_diary_longest': {'ru': 'Самая длинная', 'en': 'Longest'},

  // --- Поиск друзей по нику ---
  'profile_search_hint': {'ru': 'Поиск по нику', 'en': 'Search by nickname'},
  'profile_search_none': {'ru': 'Никого не нашлось', 'en': 'No one found'},
  'profile_add_btn': {'ru': 'Добавить', 'en': 'Add'},
  'profile_in_friends': {'ru': 'В друзьях', 'en': 'Friends'},
  'profile_request_pending': {'ru': 'Ждёт ответа', 'en': 'Pending'},
  'profile_or_code': {'ru': 'Или по коду друга', 'en': 'Or by friend code'},
  // --- Статистика сериала (экран из меню ⋮) ---
  'ss_screen_time': {'ru': 'ВРЕМЯ У ЭКРАНА', 'en': 'SCREEN TIME'},
  'ss_min_unit': {'ru': 'мин', 'en': 'min'},
  'ss_hm': {'ru': '{h} ч {m} мин', 'en': '{h}h {m}m'},
  'ss_h': {'ru': '{h} ч', 'en': '{h}h'},
  'ss_m': {'ru': '{m} мин', 'en': '{m}m'},
  'ss_avg': {'ru': 'средняя {v}', 'en': 'average {v}'},
  'ss_timeline': {'ru': 'Путь по сезонам', 'en': 'Season by season'},
  'ss_rank_title': {
    'ru': 'Сезоны по оценкам',
    'en': 'Seasons by rating',
  },
  'ss_rank_sub_all': {
    'ru': 'Средняя твоих оценок, от лучшего к худшему',
    'en': 'Your average rating, best to worst',
  },
  'ss_rank_sub_short': {
    'ru': 'Лучший и худший сезон по твоим оценкам',
    'en': 'Your best and worst season',
  },
  'ss_rank_best': {
    'ru': 'Лучший сезон',
    'en': 'Best season',
  },
  'ss_rank_worst': {
    'ru': 'Худший сезон',
    'en': 'Worst season',
  },
  'ss_rank_expand': {
    'ru': 'Показать все сезоны',
    'en': 'Show all seasons',
  },
  'ss_rank_collapse': {
    'ru': 'Оставить лучший и худший',
    'en': 'Show best and worst only',
  },
  'ss_started': {'ru': 'Начали с серии «{t}»', 'en': 'Started with “{t}”'},
  // ---------- Рецензии по сезонам ----------
  'scope_whole': {'ru': 'Весь сериал', 'en': 'Whole series'},
  'scope_season': {'ru': 'Сезон {n}', 'en': 'Season {n}'},
  'scope_seasons': {'ru': 'Сезоны {a}–{b}', 'en': 'Seasons {a}–{b}'},
  'rvs_scope_title': {'ru': 'О чём рецензия', 'en': 'What the review covers'},
  'rvs_mode_one': {'ru': 'Один сезон', 'en': 'One season'},
  'rvs_mode_range': {'ru': 'Диапазон', 'en': 'Range'},
  'rvs_taken': {'ru': 'занят', 'en': 'taken'},
  'rvs_taken_in': {
    'ru': '{season} — в рецензии «{title}»',
    'en': '{season} is in “{title}”',
  },
  'rvs_whole_taken': {
    'ru': 'Рецензия на весь сериал уже есть',
    'en': 'There is already a review of the whole series',
  },
  'rvs_range_hint': {
    'ru': 'Отметь первый и последний сезон',
    'en': 'Tap the first and the last season',
  },
  'rvs_eps_short': {'ru': '{n} сер.', 'en': '{n} ep.'},
  'rvs_change': {'ru': 'Изменить', 'en': 'Change'},
  'rvs_my_reviews': {'ru': 'Мои рецензии · {n}', 'en': 'My reviews · {n}'},
  'rvs_collapse': {'ru': 'Свернуть', 'en': 'Collapse'},
  'rvs_expand': {'ru': 'Развернуть', 'en': 'Expand'},
  'rvs_summary_short': {'ru': 'Свод {v}', 'en': 'Summary {v}'},
  'rvs_episodes_box': {'ru': 'По сериям', 'en': 'By episodes'},
  'rvs_seasons_one': {'ru': '{n} сезон', 'en': '{n} season'},
  'rvs_seasons_few': {'ru': '{n} сезона', 'en': '{n} seasons'},
  'rvs_seasons_many': {'ru': '{n} сезонов', 'en': '{n} seasons'},
  'rvs_write': {'ru': 'Написать', 'en': 'Write'},
  'rvs_not_in_summary': {'ru': 'не входит в свод', 'en': 'not in the summary'},
  'rvs_draft': {'ru': 'черновик', 'en': 'draft'},
  'rvs_summary': {'ru': 'Свод по рецензиям', 'en': 'Reviews summary'},
  'rvs_by_reviews': {'ru': 'По рецензиям', 'en': 'By reviews'},
  'rvs_by_review': {'ru': 'По рецензии', 'en': 'By review'},
  'rvs_key_episodes': {'ru': 'серии', 'en': 'episodes'},
  'rvs_key_review': {'ru': 'рецензия', 'en': 'review'},
  'rvs_score_from_summary': {
    'ru': 'Оценка сериала берётся из свода',
    'en': 'The series score comes from the summary',
  },
  'rvs_set_confirm_title': {
    'ru': 'Выставить сериалу {v}?',
    'en': 'Use {v} for the series?',
  },
  'rvs_set_confirm_body': {
    'ru': 'Оценка сериала станет {v} вместо {e} по сериям. Вернуть её можно кнопкой «Вернуть» под оценкой.',
    'en': 'The series score becomes {v} instead of {e} by episodes. «Revert» under the score brings it back.',
  },
  'rvs_set_confirm_body_plain': {
    'ru': 'Оценка сериала станет {v}. Вернуть её можно кнопкой «Вернуть» под оценкой.',
    'en': 'The series score becomes {v}. «Revert» under the score brings it back.',
  },
  'rvs_set_confirm_ok': {'ru': 'Выставить', 'en': 'Use it'},
  'rvs_hide_set': {'ru': 'Убрать кнопку', 'en': 'Hide the button'},
  'rvs_show_set': {
    'ru': 'Вернуть кнопку «Выставить сериалу»',
    'en': 'Show «Use for the series» again',
  },
  'rvs_hide_title': {'ru': 'Убрать кнопку?', 'en': 'Hide the button?'},
  'rvs_hide_body': {
    'ru': 'Кнопка «Выставить сериалу» пропадёт у этого сериала. Вернуть её можно значком справа от «Свод по рецензиям».',
    'en': '«Use for the series» disappears for this series. The icon next to «Reviews summary» brings it back.',
  },
  'rvs_hide_ok': {'ru': 'Убрать', 'en': 'Hide'},
  'rvs_episodes_line': {'ru': 'По сериям {v}', 'en': 'Episodes {v}'},
  'rvs_back': {'ru': 'Вернуть', 'en': 'Revert'},
  'rvs_score_locked': {
    'ru': 'Оценку даёт свод рецензий. «Вернуть» снова поставит среднюю по сериям.',
    'en': 'The score comes from reviews. “Revert” brings back the episode average.',
  },
  'rvs_scope_failed': {
    'ru': 'Эти сезоны уже в другой рецензии',
    'en': 'These seasons are already in another review',
  },
  'rvs_by_episodes': {'ru': 'по сериям {v}', 'en': 'episodes {v}'},
  'rvs_hint_empty': {
    'ru': 'Оцени пункты ниже, из них сложится оценка.',
    'en': 'Rate the criteria below to get a score.',
  },
  'rvs_hint_part': {
    'ru': 'Средняя по пунктам. Пойдёт в свод по рецензиям.',
    'en': 'Criteria average. It goes into the reviews summary.',
  },
  'rvs_hint_whole': {
    'ru': 'Средняя по пунктам. У сериала сейчас {v} по сериям.',
    'en': 'Criteria average. The series is at {v} by episodes.',
  },
  'rvs_hint_whole_plain': {
    'ru': 'Средняя по пунктам.',
    'en': 'Criteria average.',
  },
  'rvs_set_series': {'ru': 'Выставить сериалу {v}', 'en': 'Use {v} for the series'},
  'rvs_score_from_this': {
    'ru': 'Оценка сериала берётся из этой рецензии',
    'en': 'The series score comes from this review',
  },
  'rvs_same': {
    'ru': 'Рецензии и серии сходятся.',
    'en': 'Reviews and episodes agree.',
  },
  'rvs_stricter': {
    'ru': 'Рецензии строже серий на {d}.',
    'en': 'Reviews are {d} stricter than episodes.',
  },
  'rvs_softer': {
    'ru': 'Рецензии мягче серий на {d}.',
    'en': 'Reviews are {d} kinder than episodes.',
  },
  'rvs_most': {
    'ru': 'Сильнее всего разошёлся {season}.',
    'en': 'The biggest gap is in {season}.',
  },
  // ---------- Финал и «Догнал» (лента, экран сериала, постер) ----------
  'fin_line': {'ru': 'Финал · {eps}', 'en': 'Finale · {eps}'},
  'fin_line_span': {'ru': 'Финал · {eps} {span}', 'en': 'Finale · {eps} {span}'},
  'fin_span_day': {'ru': 'за один день', 'en': 'in one day'},
  'fin_span_days_one': {'ru': 'за {n} день', 'en': 'in {n} day'},
  'fin_span_days_few': {'ru': 'за {n} дня', 'en': 'in {n} days'},
  'fin_span_days_many': {'ru': 'за {n} дней', 'en': 'in {n} days'},
  'fin_span_months_one': {'ru': 'за {n} месяц', 'en': 'in {n} month'},
  'fin_span_months_few': {'ru': 'за {n} месяца', 'en': 'in {n} months'},
  'fin_span_months_many': {'ru': 'за {n} месяцев', 'en': 'in {n} months'},
  'fin_span_years_one': {'ru': 'за {n} год', 'en': 'in {n} year'},
  'fin_span_years_few': {'ru': 'за {n} года', 'en': 'in {n} years'},
  'fin_span_years_many': {'ru': 'за {n} лет', 'en': 'in {n} years'},
  'fin_pill': {'ru': 'Досмотрел {date}', 'en': 'Finished {date}'},
  'fin_pill_nodate': {'ru': 'Досмотрел', 'en': 'Finished'},
  'season_ord': {'ru': '{n}-й сезон', 'en': 'season {n}'},
  'catch_wait': {
    'ru': 'Догнал · ждём {season}',
    'en': 'Caught up · waiting for {season}',
  },
  'catch_next_season': {
    'ru': 'Догнал · {season} {date}',
    'en': 'Caught up · {season} on {date}',
  },
  'catch_next_ep': {
    'ru': 'Догнал · новая серия {date}',
    'en': 'Caught up · new episode {date}',
  },
  'catch_past': {'ru': 'Догнал {season}', 'en': 'Caught up on {season}'},
  'ss_finished': {
    'ru': '«{t}». Сериал досмотрен',
    'en': '“{t}”. Series finished',
  },
  'ss_last': {
    'ru': 'Последняя отмеченная — «{t}»',
    'en': 'Last watched: “{t}”',
  },
  'ss_best_series': {
    'ru': '«{t}» — лучшая серия сериала, {s}',
    'en': '“{t}” is the best episode of the series, {s}',
  },
  'ss_worst_series': {
    'ru': 'Самая низкая оценка сериала — «{t}», {s}',
    'en': 'Lowest rating of the series: “{t}”, {s}',
  },
  'ss_best_season': {
    'ru': 'Лучшая в сезоне — «{t}», {s}',
    'en': 'Best of the season: “{t}”, {s}',
  },
  'ss_pause': {'ru': 'Пауза {d}', 'en': 'Break of {d}'},
  'ss_came_back': {
    'ru': 'После {s}-го сезона вернулись {date}',
    'en': 'Came back after season {s} on {date}',
  },
  'ss_no_marks': {
    'ru': 'Отметьте хотя бы одну серию, и здесь появится статистика',
    'en': 'Mark at least one episode to see statistics here',
  },
  'ss_days_one': {'ru': '{n} день', 'en': '{n} day'},
  'ss_days_few': {'ru': '{n} дня', 'en': '{n} days'},
  'ss_days_many': {'ru': '{n} дней', 'en': '{n} days'},
  'ss_months_one': {'ru': '{n} месяц', 'en': '{n} month'},
  'ss_months_few': {'ru': '{n} месяца', 'en': '{n} months'},
  'ss_months_many': {'ru': '{n} месяцев', 'en': '{n} months'},
  'ss_years_one': {'ru': '{n} год', 'en': '{n} year'},
  'ss_years_few': {'ru': '{n} года', 'en': '{n} years'},
  'ss_years_many': {'ru': '{n} лет', 'en': '{n} years'},
  'ss_episodes_one': {'ru': '{n} серия', 'en': '{n} episode'},
  'ss_episodes_few': {'ru': '{n} серии', 'en': '{n} episodes'},
  'ss_episodes_many': {'ru': '{n} серий', 'en': '{n} episodes'},
  'ss_of_episodes_one': {'ru': '{a} из {n} серии', 'en': '{a} of {n} episode'},
  'ss_of_episodes_few': {'ru': '{a} из {n} серий', 'en': '{a} of {n} episodes'},
  'ss_of_episodes_many': {
    'ru': '{a} из {n} серий',
    'en': '{a} of {n} episodes',
  },
  'ss_of_season_episodes_one': {
    'ru': '{a} из {n} серии сезона',
    'en': '{a} of {n} episode this season',
  },
  'ss_of_season_episodes_few': {
    'ru': '{a} из {n} серий сезона',
    'en': '{a} of {n} episodes this season',
  },
  'ss_of_season_episodes_many': {
    'ru': '{a} из {n} серий сезона',
    'en': '{a} of {n} episodes this season',
  },
  'ss_nonstop_days_one': {
    'ru': 'это {n} сутки без перерыва',
    'en': "that's {n} day nonstop",
  },
  'ss_nonstop_days_few': {
    'ru': 'это {n} суток без перерыва',
    'en': "that's {n} days nonstop",
  },
  'ss_nonstop_days_many': {
    'ru': 'это {n} суток без перерыва',
    'en': "that's {n} days nonstop",
  },
  'ss_like_movies_one': {
    'ru': 'как {n} фильм по два часа',
    'en': 'like {n} two-hour movie',
  },
  'ss_like_movies_few': {
    'ru': 'как {n} фильма по два часа',
    'en': 'like {n} two-hour movies',
  },
  'ss_like_movies_many': {
    'ru': 'как {n} фильмов по два часа',
    'en': 'like {n} two-hour movies',
  },
  'ss_record_one': {
    'ru': 'Рекорд сериала: {n} серия подряд, {date}, {time}',
    'en': 'Series record: {n} episode in a row, {date}, {time}',
  },
  'ss_record_few': {
    'ru': 'Рекорд сериала: {n} серии подряд, {date}, {time}',
    'en': 'Series record: {n} episodes in a row, {date}, {time}',
  },
  'ss_record_many': {
    'ru': 'Рекорд сериала: {n} серий подряд, {date}, {time}',
    'en': 'Series record: {n} episodes in a row, {date}, {time}',
  },
  'ss_binge_day_one': {
    'ru': 'Марафон: {n} серия за день, {date}',
    'en': 'Binge: {n} episode in a day, {date}',
  },
  'ss_binge_day_few': {
    'ru': 'Марафон: {n} серии за день, {date}',
    'en': 'Binge: {n} episodes in a day, {date}',
  },
  'ss_binge_day_many': {
    'ru': 'Марафон: {n} серий за день, {date}',
    'en': 'Binge: {n} episodes in a day, {date}',
  },
  'ss_rewatched_one': {
    'ru': 'Серию «{t}» пересматривали ещё {n} раз',
    'en': 'Rewatched “{t}” {n} more time',
  },
  'ss_rewatched_few': {
    'ru': 'Серию «{t}» пересматривали ещё {n} раза',
    'en': 'Rewatched “{t}” {n} more times',
  },
  'ss_rewatched_many': {
    'ru': 'Серию «{t}» пересматривали ещё {n} раз',
    'en': 'Rewatched “{t}” {n} more times',
  },
  'ss_undated_one': {
    'ru': 'У {n} серии нет даты: она учтена во времени, но не на линии',
    'en': '{n} episode has no date: it counts toward the time but not the timeline',
  },
  'ss_undated_few': {
    'ru': 'У {n} серий нет даты: они учтены во времени, но не на линии',
    'en': '{n} episodes have no date: they count toward the time but not the timeline',
  },
  'ss_undated_many': {
    'ru': 'У {n} серий нет даты: они учтены во времени, но не на линии',
    'en': '{n} episodes have no date: they count toward the time but not the timeline',
  },
  // ------------------------------- Рецензии -------------------------------
  'activity_reviewed': {
    'ru': 'написал рецензию на «{title}»',
    'en': 'reviewed “{title}”',
  },
  'friend_reviews': {'ru': 'Рецензии · {n}', 'en': 'Reviews · {n}'},
  'rv_add': {'ru': 'Добавить', 'en': 'Add'},
  'rv_add_pro': {'ru': 'Сильная сторона', 'en': 'Strong point'},
  'rv_add_con': {'ru': 'Слабая сторона', 'en': 'Weak point'},
  'rv_add_hint': {'ru': 'Своими словами', 'en': 'In your own words'},
  'rv_avg_is': {'ru': 'По пунктам выходит', 'en': 'Your criteria average'},
  'rv_avg_short': {'ru': 'среднее {v}', 'en': 'average {v}'},
  'rv_body_hint': {
    'ru': 'Что осталось с вами после титров? С чего фильм начинается, где проседает, чем цепляет. Работает Markdown: **жирный**, _курсив_, > цитата, ||спойлер||.',
    'en': 'What stayed with you after the credits? How it opens, where it sags, what hooks you. Markdown works: **bold**, _italic_, > quote, ||spoiler||.',
  },
  'rv_continue': {'ru': 'Продолжить', 'en': 'Continue'},
  'rv_pros': {'ru': 'Сильное', 'en': 'Strengths'},
  'rv_cons': {'ru': 'Слабое', 'en': 'Weaknesses'},
  'rv_criteria': {'ru': 'По пунктам', 'en': 'By criteria'},
  'rv_criteria_hint': {
    'ru': 'Нажмите на число, чтобы ввести его точно. Удержание сбрасывает пункт.',
    'en': 'Tap a number to type it exactly. Hold to clear it.',
  },
  'rv_customize': {'ru': 'Настроить', 'en': 'Customize'},
  'rv_customize_title': {'ru': 'Пункты разбора', 'en': 'Review criteria'},
  'rv_customize_sub': {
    'ru': 'Выберите, что оценивать. Набор сохранится для следующих рецензий.',
    'en': 'Pick what to rate. The set stays for your next reviews.',
  },
  'rv_delete': {'ru': 'Удалить рецензию', 'en': 'Delete review'},
  'rv_delete_q': {'ru': 'Удалить рецензию?', 'en': 'Delete this review?'},
  'rv_delete_sub': {
    'ru': 'Текст, оценки по пунктам и вердикт пропадут. Общая оценка фильма останется.',
    'en': 'The text, criteria scores and verdict will be gone. Your overall rating stays.',
  },
  'rv_divergence': {
    'ru': 'Больше всего вы расходитесь в пункте «{crit}»: {name} — {a}, вы — {b}.',
    'en': 'You differ most on {crit}: {name} gave {a}, you gave {b}.',
  },
  'rv_draft_saved': {'ru': 'Черновик сохранён', 'en': 'Draft saved'},
  'rv_editor_title': {'ru': 'Рецензия', 'en': 'Review'},
  'rv_empty': {
    'ru': 'Поставьте оценку по пунктам, вердикт или напишите пару строк',
    'en': 'Add a criterion score, a verdict or a couple of lines',
  },
  'rv_fmt_bold': {'ru': 'Жирный', 'en': 'Bold'},
  'rv_fmt_italic': {'ru': 'Курсив', 'en': 'Italic'},
  'rv_fmt_heading': {'ru': 'Заголовок', 'en': 'Heading'},
  'rv_fmt_quote': {'ru': 'Цитата', 'en': 'Quote'},
  'rv_fmt_list': {'ru': 'Список', 'en': 'List'},
  'rv_fmt_strike': {'ru': 'Зачёркнутый', 'en': 'Strikethrough'},
  'rv_fmt_rule': {'ru': 'Разделитель', 'en': 'Divider'},
  'rv_fmt_term': {'ru': 'Термин', 'en': 'Term'},
  'rv_fmt_help': {'ru': 'Как оформлять', 'en': 'Formatting'},
  'rv_help_sub': {
    'ru': 'Пишите знаки прямо в тексте или жмите кнопки на панели.',
    'en': 'Type the marks right in the text or use the toolbar.',
  },
  'rv_friend': {'ru': 'Друг', 'en': 'Friend'},
  'rv_gate_title': {
    'ru': 'В рецензии есть спойлеры',
    'en': 'This review has spoilers',
  },
  'rv_gate_sub': {
    'ru': 'Автор предупредил: текст раскрывает сюжет. Если ещё не смотрели, отложите до просмотра.',
    'en': 'The author warns the text gives the plot away. Haven’t watched it yet? Save it for later.',
  },
  'rv_gate_open': {'ru': 'Показать текст', 'en': 'Show the text'},
  'rv_glossary': {'ru': 'Словарь критика', 'en': 'Critic’s glossary'},
  'rv_glossary_sub': {
    'ru': 'Термин встанет в текст с пунктиром. Друг нажмёт на него и прочтёт определение на своём языке.',
    'en': 'The term goes into your text with a dotted underline. A friend taps it to read the definition in their language.',
  },
  'rv_glossary_search': {'ru': 'Найти термин', 'en': 'Find a term'},
  'rv_glossary_all': {'ru': 'Все', 'en': 'All'},
  'rv_insert': {'ru': 'Вставить', 'en': 'Insert'},
  'rv_keep_draft': {'ru': 'Оставить черновиком', 'en': 'Keep as draft'},
  'rv_kind_movie': {'ru': 'фильм', 'en': 'film'},
  'rv_kind_series': {'ru': 'сериал', 'en': 'series'},
  'rv_label_friend': {'ru': 'Рецензия · {title}', 'en': 'Review · {title}'},
  'rv_label_mine': {
    'ru': 'Моя рецензия · {title}',
    'en': 'My review · {title}',
  },
  'rv_minutes': {'ru': '{n} мин', 'en': '{n} min'},
  'rv_read_min': {'ru': '{n} мин чтения', 'en': '{n} min read'},
  'rv_mode_edit': {'ru': 'Правка', 'en': 'Edit'},
  'rv_mode_preview': {'ru': 'Просмотр', 'en': 'Preview'},
  'rv_next': {'ru': 'Далее', 'en': 'Next'},
  'rv_open_mine': {'ru': 'Открыть мою рецензию', 'en': 'Open my review'},
  'rv_overall': {'ru': 'Общая оценка', 'en': 'Overall score'},
  'rv_preview_empty': {
    'ru': 'Здесь появится рецензия, как её увидят читатели.',
    'en': 'Your review will appear here the way readers see it.',
  },
  'rv_preview_friends': {
    'ru': 'Так рецензию увидят друзья',
    'en': 'How friends will see it',
  },
  'rv_preview_me': {
    'ru': 'Так выглядит рецензия',
    'en': 'How your review looks',
  },
  'rv_preview_full': {'ru': 'Открыть целиком', 'en': 'Open full page'},
  'rv_publish': {'ru': 'Опубликовать', 'en': 'Publish'},
  'rv_published': {'ru': 'Рецензия опубликована', 'en': 'Review published'},
  'rv_save': {'ru': 'Сохранить', 'en': 'Save'},
  'rv_saved': {'ru': 'Рецензия сохранена', 'en': 'Review saved'},
  'rv_read_full': {'ru': 'Читать целиком', 'en': 'Read in full'},
  'rv_remove': {'ru': 'Убрать', 'en': 'Remove'},
  'rv_reply': {
    'ru': 'Ответить своей рецензией',
    'en': 'Reply with your review',
  },
  'rv_set_avg': {'ru': 'Поставить {v}', 'en': 'Use {v}'},
  'rv_share': {'ru': 'Видят друзья', 'en': 'Friends can see it'},
  'rv_share_sub': {
    'ru': 'Рецензия появится в их ленте и в вашем профиле',
    'en': 'It shows up in their feed and on your profile',
  },
  'rv_share_login': {
    'ru': 'Войдите в аккаунт, чтобы делиться с друзьями',
    'en': 'Sign in to share with friends',
  },
  'rv_share_text': {'ru': 'Поделиться', 'en': 'Share'},
  'rv_show_all': {'ru': 'Показать все ({n})', 'en': 'Show all ({n})'},
  'rv_spoiler': {'ru': 'Спойлер', 'en': 'Spoiler'},
  'rv_spoiler_hidden': {
    'ru': 'Скрытый спойлер, нажмите, чтобы открыть',
    'en': 'Hidden spoiler, tap to reveal',
  },
  'rv_spoiler_mask': {'ru': '[спойлер]', 'en': '[spoiler]'},
  'rv_spoilers': {'ru': 'В тексте спойлеры', 'en': 'Text has spoilers'},
  'rv_spoilers_sub': {
    'ru': 'Друзья увидят текст только после нажатия',
    'en': 'Friends see the text only after a tap',
  },
  'rv_status_draft': {'ru': 'Черновик', 'en': 'Draft'},
  'rv_status_friends': {'ru': 'Видят друзья', 'en': 'Friends can see'},
  'rv_status_private': {'ru': 'Только вы', 'en': 'Only you'},
  'rv_step_rate': {'ru': 'Оценка', 'en': 'Rating'},
  'rv_step_text': {'ru': 'Текст', 'en': 'Text'},
  'rv_step_publish': {'ru': 'Публикация', 'en': 'Publish'},
  'rv_suggestions': {'ru': 'Подсказки', 'en': 'Suggestions'},
  'rv_tap_to_reveal': {'ru': 'Нажмите, чтобы открыть', 'en': 'Tap to reveal'},
  'rv_title_hint': {'ru': 'Заголовок рецензии', 'en': 'Review headline'},
  'rv_to_text': {'ru': 'К тексту', 'en': 'On to the text'},
  'rv_toolbar': {'ru': 'Разметка', 'en': 'Formatting'},
  'rv_untitled': {'ru': 'Без заголовка', 'en': 'Untitled'},
  'rv_verdict': {'ru': 'Вердикт', 'en': 'Verdict'},
  'rv_verdict_hint': {
    'ru': 'по оценке подходит «{v}»',
    'en': 'your score suggests “{v}”',
  },
  'rv_words_one': {'ru': '{n} слово', 'en': '{n} word'},
  'rv_words_few': {'ru': '{n} слова', 'en': '{n} words'},
  'rv_words_many': {'ru': '{n} слов', 'en': '{n} words'},
  'rv_you': {'ru': 'Вы', 'en': 'You'},
  'rv_you_and': {'ru': 'Вы и {name}', 'en': 'You and {name}'},
  'crit_story': {'ru': 'Сюжет', 'en': 'Plot'},
  'crit_direction': {'ru': 'Режиссура', 'en': 'Direction'},
  'crit_acting': {'ru': 'Актёры', 'en': 'Acting'},
  'crit_visuals': {'ru': 'Картинка', 'en': 'Visuals'},
  'crit_sound': {'ru': 'Звук', 'en': 'Sound'},
  'crit_pace': {'ru': 'Темп', 'en': 'Pacing'},
  'crit_script': {'ru': 'Сценарий', 'en': 'Screenplay'},
  'crit_characters': {'ru': 'Персонажи', 'en': 'Characters'},
  'crit_atmosphere': {'ru': 'Атмосфера', 'en': 'Atmosphere'},
  'crit_music': {'ru': 'Музыка', 'en': 'Music'},
  'crit_effects': {'ru': 'Спецэффекты', 'en': 'Effects'},
  'crit_editing': {'ru': 'Монтаж', 'en': 'Editing'},
  'crit_ending': {'ru': 'Финал', 'en': 'Ending'},
  'crit_humor': {'ru': 'Юмор', 'en': 'Humor'},
  'crit_originality': {'ru': 'Оригинальность', 'en': 'Originality'},
  'verdict_masterpiece': {'ru': 'Шедевр', 'en': 'Masterpiece'},
  'verdict_must': {'ru': 'Обязательно', 'en': 'Must-see'},
  'verdict_worth': {'ru': 'Стоит времени', 'en': 'Worth your time'},
  'verdict_niche': {'ru': 'На любителя', 'en': 'Acquired taste'},
  'verdict_miss': {'ru': 'Мимо', 'en': 'Skip it'},
  'term_group_story': {'ru': 'Сюжет', 'en': 'Story'},
  'term_group_camera': {'ru': 'Камера и монтаж', 'en': 'Camera & editing'},
  'term_group_sound': {'ru': 'Звук', 'en': 'Sound'},
  'term_group_genre': {'ru': 'Жанр и тон', 'en': 'Genre & tone'},
  'tag_twist': {'ru': 'Неожиданный финал', 'en': 'Surprise ending'},
  'tag_atmosphere': {'ru': 'Атмосфера', 'en': 'Atmosphere'},
  'tag_acting': {'ru': 'Игра актёров', 'en': 'Performances'},
  'tag_visuals': {'ru': 'Картинка', 'en': 'Visuals'},
  'tag_music': {'ru': 'Музыка', 'en': 'Music'},
  'tag_dialogues': {'ru': 'Диалоги', 'en': 'Dialogue'},
  'tag_tension': {'ru': 'Держит в напряжении', 'en': 'Keeps you on edge'},
  'tag_characters': {'ru': 'Живые персонажи', 'en': 'Characters feel real'},
  'tag_humor': {'ru': 'Юмор', 'en': 'Humor'},
  'tag_idea': {'ru': 'Сильная идея', 'en': 'Strong idea'},
  'tag_slow': {'ru': 'Затянуто', 'en': 'Drags'},
  'tag_predictable': {'ru': 'Предсказуемо', 'en': 'Predictable'},
  'tag_plotholes': {'ru': 'Дыры в сюжете', 'en': 'Plot holes'},
  'tag_weak_ending': {'ru': 'Слабый финал', 'en': 'Weak ending'},
  'tag_overacting': {'ru': 'Переигрывают', 'en': 'Overacting'},
  'tag_cgi': {'ru': 'Слабая графика', 'en': 'Weak CGI'},
  'tag_flat_characters': {'ru': 'Плоские персонажи', 'en': 'Flat characters'},
  'tag_cliches': {'ru': 'Штампы', 'en': 'Clichés'},
  'tag_boring': {'ru': 'Скучно', 'en': 'Boring'},
  'tag_not_my_genre': {'ru': 'Не мой жанр', 'en': 'Not my genre'},
  'tag_hard_to_watch': {'ru': 'Тяжело смотреть', 'en': 'Hard to watch'},
  'tag_dumb_plot': {'ru': 'Глупый сюжет', 'en': 'Silly plot'},
  'tag_confusing': {'ru': 'Непонятно', 'en': 'Confusing'},
  'tag_not_funny': {'ru': 'Не смешно', 'en': 'Not funny'},
  'tag_bad_dub': {'ru': 'Плохая озвучка', 'en': 'Bad dubbing'},

  // ---------------- Брошенный фильм (KADR-1) ----------------
  'drop_title': {'ru': 'Где бросили?', 'en': 'Where did you stop?'},
  'drop_when_q': {'ru': 'Когда бросили?', 'en': 'When did you drop it?'},
  'drop_stopped_at': {'ru': 'Остановились на', 'en': 'Stopped at'},
  'drop_of_min': {'ru': '/ {m} мин', 'en': '/ {m} min'},
  'drop_min': {'ru': 'мин', 'en': 'min'},
  'drop_share': {'ru': '{p}% фильма', 'en': '{p}% of the film'},
  'drop_minute_skip': {
    'ru': 'Минуту можно не ставить',
    'en': 'The minute is optional',
  },
  'drop_why': {'ru': 'Что не так', 'en': 'What went wrong'},
  'drop_added': {
    'ru': 'Брошено. Попытка в «Просмотрено»',
    'en': 'Dropped. The attempt is in Watched',
  },
  'drop_added_undated': {
    'ru': 'Брошено. Без даты попытка в ленту не попадает',
    'en': 'Dropped. Without a date the attempt stays out of the feed',
  },
  'dropped_plain': {'ru': 'Брошен', 'en': 'Dropped'},
  'drop_on': {'ru': 'Брошен {date}', 'en': 'Dropped {date}'},
  'drop_at_of': {'ru': 'на {n}-й минуте из {m}', 'en': 'at minute {n} of {m}'},
  'drop_at': {'ru': 'на {n}-й минуте', 'en': 'at minute {n}'},
  'drop_feed_at': {'ru': 'Брошен на {n}-й мин', 'en': 'Dropped at {n} min'},
  'drop_list_at': {'ru': 'брошен на {n}-й мин', 'en': 'dropped at {n} min'},
  'drop_at_short': {'ru': 'на {n}-й мин', 'en': 'at {n} min'},
  'drop_no_details': {
    'ru': 'Минута и причины не указаны',
    'en': 'No minute or reasons',
  },
  'drop_finished': {'ru': 'Досмотрел', 'en': 'Finished it'},
  'drop_cleared': {
    'ru': 'Пометка «брошен» снята',
    'en': 'No longer marked as dropped',
  },
  'drop_score_label': {
    'ru': 'Оценка брошенного просмотра',
    'en': 'Rating of the dropped viewing',
  },
  'drop_rewatch': {'ru': 'Бросить пересмотр', 'en': 'Drop this rewatch'},
  'more_actions': {'ru': 'Ещё действия', 'en': 'More actions'},

  // ---------------- Циклы с YouTube ----------------
  'yt_issues': {'ru': 'Выпуски', 'en': 'Issues'},
  'yt_issues_n_one': {'ru': '{n} выпуск', 'en': '{n} issue'},
  'yt_issues_n_few': {'ru': '{n} выпуска', 'en': '{n} issues'},
  'yt_issues_n_many': {'ru': '{n} выпусков', 'en': '{n} issues'},
  'yt_issues_short': {'ru': 'вып.', 'en': 'iss.'},
  'yt_published': {'ru': 'вышел {date}', 'en': 'out {date}'},
  'yt_last': {'ru': 'последний вышел {date}', 'en': 'latest out {date}'},
  'yt_watch': {'ru': 'Смотреть в YouTube', 'en': 'Watch on YouTube'},
  'yt_watch_n': {'ru': 'Смотреть {n} в YouTube', 'en': 'Watch {n} on YouTube'},
  'yt_mark_all': {'ru': 'Отметить все выпуски', 'en': 'Mark all issues'},
  'yt_avg': {'ru': 'Средняя по выпускам', 'en': 'Issue average'},
  'yt_open_playlist': {'ru': 'Плейлист в YouTube', 'en': 'Playlist on YouTube'},
  'yt_notify': {
    'ru': 'Сообщать о новых выпусках',
    'en': 'Notify about new issues',
  },
  'yt_searching': {
    'ru': 'Ищу ролик и его цикл на канале…',
    'en': 'Looking up the video and its series on the channel…',
  },
  'yt_not_found': {
    'ru': 'Ролик не нашёлся. Проверь ссылку и интернет',
    'en': 'Couldn’t find the video. Check the link and your connection',
  },
  'yt_link_hint': {
    'ru': 'Ссылка на {n} из этого плейлиста',
    'en': 'The link is {n} from this playlist',
  },
  'yt_open': {'ru': 'Открыть', 'en': 'Open'},
  'yt_add_cycle': {'ru': 'Добавить цикл', 'en': 'Add the series'},
  'yt_add_only_video': {
    'ru': 'Добавить только этот ролик',
    'en': 'Add just this video',
  },
  'yt_add_video': {'ru': 'Добавить видео', 'en': 'Add the video'},
  'yt_seen_q': {'ru': 'Что уже посмотрел?', 'en': 'What have you watched?'},
  'yt_last_seen': {'ru': 'Последний просмотренный', 'en': 'Last watched'},
  'yt_nothing': {'ru': 'Ничего', 'en': 'None'},
  'yt_upto_hint': {
    'ru': 'Выпуски до {n} встанут просмотренными без даты',
    'en': 'Issues up to {n} will be marked watched with no date',
  },
  'yt_new_issues': {'ru': 'Новые выпуски', 'en': 'New issues'},
  'yt_new_issues_sub': {
    'ru': 'Пуш, как о новой серии',
    'en': 'A push, like for a new episode',
  },
  'yt_add': {'ru': 'Добавить', 'en': 'Add'},
  'yt_notif_title': {'ru': 'Новый выпуск', 'en': 'New issue out'},

  // ---------------- Фильм в несколько заходов ----------------
  'pause_later': {'ru': 'Досмотрю потом', 'en': 'Finish later'},
  'pause_title': {'ru': 'Где остановились?', 'en': 'Where did you stop?'},
  'pause_started': {'ru': 'Начал смотреть', 'en': 'Started watching'},
  'pause_chip': {'ru': 'Начат', 'en': 'Started'},
  'pause_on': {'ru': 'Начат {date}', 'en': 'Started {date}'},
  'pause_at_of': {
    'ru': 'остановился на {n}-й минуте из {m}',
    'en': 'stopped at minute {n} of {m}',
  },
  'pause_at': {
    'ru': 'остановился на {n}-й минуте',
    'en': 'stopped at minute {n}',
  },
  'pause_feed_of': {'ru': '{n} из {m} мин', 'en': '{n} of {m} min'},
  'pause_feed_at': {
    'ru': 'Остановился на {n}-й мин',
    'en': 'Stopped at {n} min',
  },
  'pause_field': {'ru': 'Остановился', 'en': 'Stopped at'},
  'pause_no_min': {'ru': 'Минута не указана', 'en': 'No minute set'},
  'pause_left': {'ru': 'осталось {n} мин', 'en': '{n} min left'},
  'pause_saved': {
    'ru': 'Запомнил, где остановился',
    'en': 'Saved where you stopped',
  },
  'finish_q': {'ru': 'Когда досмотрели?', 'en': 'When did you finish it?'},
  'rate_after_finish': {
    'ru': 'Досмотрите фильм, чтобы его оценить',
    'en': 'Finish the movie to rate it',
  },
  'start_same_day': {'ru': 'В тот же день', 'en': 'Same day'},
  'view_finished_at': {'ru': 'Досмотрел', 'en': 'Finished'},
  'trace_started': {'ru': 'начал', 'en': 'started'},
  'trace_continued': {'ru': 'продолжил', 'en': 'continued'},
  'trace_at': {'ru': '{what} · до {n}-й мин', 'en': '{what} · up to {n} min'},
  // Полки подсказок по темам: причины брошенного, «Сильное» и «Слабое».
  'shelf_story': {'ru': 'Сюжет', 'en': 'Story'},
  'shelf_cast': {'ru': 'Герои', 'en': 'Characters'},
  'shelf_feel': {'ru': 'Ощущения', 'en': 'Feel'},
  'shelf_look': {'ru': 'Картинка и звук', 'en': 'Look & sound'},
  'shelf_own': {'ru': 'Свои', 'en': 'Yours'},
  'shelf_people': {'ru': 'Люди', 'en': 'People'},

  // ---------------- Просмотры и рецензии по пересмотрам ----------------
  'views_n_one': {'ru': '{n} просмотр', 'en': '{n} viewing'},
  'views_n_few': {'ru': '{n} просмотра', 'en': '{n} viewings'},
  'views_n_many': {'ru': '{n} просмотров', 'en': '{n} viewings'},
  'score_of_view': {'ru': 'Оценка · {view}', 'en': 'Rating · {view}'},
  'view_last_time': {'ru': 'в прошлый раз {v}', 'en': 'last time {v}'},
  'view_same_first': {
    'ru': 'Те же {v}, что в первый раз',
    'en': 'Same {v} as the first time',
  },
  'view_same_last': {
    'ru': 'Те же {v}, что в прошлый раз',
    'en': 'Same {v} as last time',
  },
  'mark_q': {'ru': 'Когда посмотрели?', 'en': 'When did you watch it?'},
  'mark_season_q': {
    'ru': 'Когда досмотрели сезон?',
    'en': 'When did you finish the season?',
  },
  'when_forgot': {'ru': 'Не помню', 'en': 'Can’t recall'},
  'mark_left_one': {
    'ru': 'осталась {n} серия из {total}',
    'en': '{n} episode left of {total}',
  },
  'mark_left_few': {
    'ru': 'осталось {n} серии из {total}',
    'en': '{n} episodes left of {total}',
  },
  'mark_left_many': {
    'ru': 'осталось {n} серий из {total}',
    'en': '{n} episodes left of {total}',
  },
  'mark_more_n': {'ru': 'Отметить ещё {n}', 'en': 'Mark {n} more'},
  'rewatch_season': {'ru': 'Пересмотреть сезон', 'en': 'Rewatch season'},
  'season_clear_all_season': {
    'ru': 'Снять все просмотры сезона',
    'en': 'Remove all season watches',
  },
  'pass_progress': {
    'ru': '{view} · {done} из {total}',
    'en': '{view} · {done} of {total}',
  },
  'pass_started': {'ru': 'начат {date}', 'en': 'started {date}'},
  'pass_done_one': {
    'ru': 'Сезон просмотрен {n} раз',
    'en': 'Season watched {n} time',
  },
  'pass_done_few': {
    'ru': 'Сезон просмотрен {n} раза',
    'en': 'Season watched {n} times',
  },
  'pass_done_many': {
    'ru': 'Сезон просмотрен {n} раз',
    'en': 'Season watched {n} times',
  },
  'pass_last': {'ru': 'в последний раз {dates}', 'en': 'last time {dates}'},
  'rewatch_finish': {'ru': 'Закончить пересмотр', 'en': 'Finish rewatch'},
  'rewatch_finished': {
    'ru': 'Пересмотр закончен, открыт {n} сезон',
    'en': 'Rewatch finished, season {n} is open',
  },
  'view_title_episode': {'ru': 'Просмотр серии', 'en': 'Episode viewing'},
  'view_when': {'ru': 'Когда', 'en': 'When'},
  'view_undated': {'ru': 'Без даты', 'en': 'No date'},
  'view_undated_short': {'ru': 'без даты', 'en': 'no date'},
  'view_diary': {'ru': 'Дневник', 'en': 'Diary'},
  'view_diary_hint': {
    'ru': 'Эмоции, где, с кем, фото, заметка',
    'en': 'Emotions, place, company, photo, note',
  },
  'diary_has_note': {'ru': 'есть запись', 'en': 'has an entry'},
  'view_review': {'ru': 'Рецензия', 'en': 'Review'},
  'view_review_none': {
    'ru': 'На этот просмотр пока нет',
    'en': 'None for this viewing yet',
  },
  'view_has_review': {'ru': 'есть рецензия', 'en': 'has a review'},
  'view_review_named': {
    'ru': 'рецензия «{title}»',
    'en': 'review “{title}”',
  },
  'view_score_n': {'ru': 'оценка {v}', 'en': 'rated {v}'},
  'view_list_title': {'ru': 'Просмотры · {n}', 'en': 'Viewings · {n}'},
  'view_more': {'ru': 'ещё {n}', 'en': '{n} more'},
  'view_numbers': {'ru': 'номера {range}', 'en': 'nos. {range}'},
  'view_step_less': {
    'ru': 'Убрать один просмотр',
    'en': 'Remove one viewing',
  },
  'view_step_more': {
    'ru': 'Добавить просмотр без даты',
    'en': 'Add an undated viewing',
  },
  'view_trend': {
    'ru': '{d} с первого раза',
    'en': '{d} since the first time',
  },
  'view_trend_same': {'ru': 'оценка та же', 'en': 'same rating'},
  'view_restore': {'ru': 'Вернуть', 'en': 'Restore'},
  'view_delete_q': {
    'ru': 'Удалить просмотр {date}?',
    'en': 'Delete the viewing of {date}?',
  },
  'view_delete_q_undated': {
    'ru': 'Удалить просмотр без даты?',
    'en': 'Delete the undated viewing?',
  },
  'view_delete_body_1': {
    'ru': 'Вместе с ним уйдёт {a}.',
    'en': 'This also removes {a}.',
  },
  'view_delete_body_2': {
    'ru': 'Вместе с ним уйдут {a} и {b}.',
    'en': 'This also removes {a} and {b}.',
  },
  'view_delete_body_3': {
    'ru': 'Вместе с ним уйдут {a}, {b} и {c}.',
    'en': 'This also removes {a}, {b} and {c}.',
  },
  'view_part_score': {'ru': 'оценка {v}', 'en': 'the {v} rating'},
  'view_part_diary': {'ru': 'запись дневника', 'en': 'the diary entry'},
  'view_part_review': {'ru': 'рецензия', 'en': 'the review'},
  'mrv_summary': {'ru': 'Свод по пересмотрам', 'en': 'Rewatch summary'},
  'mrv_diff': {'ru': 'Разница {d}', 'en': 'Change {d}'},
  'mrv_between': {'ru': 'Между рецензиями', 'en': 'Between the reviews'},
  'mrv_over_one': {'ru': 'За {n} рецензию', 'en': 'Over {n} review'},
  'mrv_over_few': {'ru': 'За {n} рецензии', 'en': 'Over {n} reviews'},
  'mrv_over_many': {'ru': 'За {n} рецензий', 'en': 'Over {n} reviews'},
  'mrv_score_down': {
    'ru': '{span} оценка упала на {d}.',
    'en': '{span} the rating dropped by {d}.',
  },
  'mrv_score_up': {
    'ru': '{span} оценка выросла на {d}.',
    'en': '{span} the rating rose by {d}.',
  },
  'mrv_score_same': {
    'ru': '{span} оценка не изменилась.',
    'en': '{span} the rating stayed the same.',
  },
  'mrv_strongest': {
    'ru': 'Сильнее всего изменился пункт «{crit}».',
    'en': '“{crit}” changed the most.',
  },
  'mrv_missing_one': {
    'ru': '{view} без рецензии',
    'en': '{view} has no review',
  },
  'mrv_missing_many': {
    'ru': 'Без рецензии: {list}',
    'en': 'No review: {list}',
  },
  'mrv_which_title': {'ru': 'О каком просмотре', 'en': 'Which viewing'},
  'mrv_no_view': {'ru': 'Без просмотра', 'en': 'No viewing'},
  'mrv_view_taken': {
    'ru': 'На этот просмотр рецензия уже есть',
    'en': 'That viewing already has a review',
  },
  'rv_prev_review_score': {
    'ru': 'в прошлой рецензии {v}',
    'en': 'previous review {v}',
  },
  'rv_ghost_key': {
    'ru': 'оценка из рецензии на {view}',
    'en': 'score from the earlier review ({view})',
  },
  'rv_then_now': {'ru': 'Тогда и сейчас', 'en': 'Then and now'},
  'rv_then_most': {
    'ru': 'Сильнее всего изменился пункт «{crit}»: было {a}, стало {b}.',
    'en': '“{crit}” changed the most: {a} then, {b} now.',
  },
  'rv_open_prev': {'ru': 'Рецензия на {view}', 'en': 'Review: {view}'},
  'rvs_none': {'ru': 'нет', 'en': 'none'},
  'rvs_which_pass': {'ru': 'Какой просмотр', 'en': 'Which viewing'},
  'rvs_tab_main': {'ru': 'Серии и рецензии', 'en': 'Episodes & reviews'},
  'rvs_tab_passes': {'ru': 'Пересмотры', 'en': 'Rewatches'},
  'rvs_pass_first': {'ru': 'Первый раз', 'en': 'First time'},
  'rvs_pass_last': {'ru': 'Последний раз', 'en': 'Latest time'},
  'rvs_pass_up': {
    'ru': 'При пересмотре сериал вырос на {d}.',
    'en': 'On rewatch the series gained {d}.',
  },
  'rvs_pass_down': {
    'ru': 'При пересмотре сериал просел на {d}.',
    'en': 'On rewatch the series lost {d}.',
  },
  'rvs_pass_same': {
    'ru': 'При пересмотре оценка сериала не изменилась.',
    'en': 'On rewatch the series rating held.',
  },
  'rvs_pass_most': {
    'ru': 'Сильнее всего изменился сезон {n}.',
    'en': 'Season {n} changed the most.',
  },
  'rvs_pass_note': {
    'ru': 'Выделена последняя рецензия сезона: она идёт в свод. «Нет» '
        'значит, что сезон смотрели, а рецензию не писали.',
    'en': 'The highlighted cell is the season’s latest review: it goes into '
        'the summary. “None” means the season was watched but not reviewed.',
  },
};

/// Базовые ru/en-строки целиком — для теста полноты переводов.
///
/// Нужен, чтобы `test/translations_complete_test.dart` мог сверить [_strings]
/// с [kTranslations]: в коде приложения строки берутся только через [tr].
const Map<String, Map<String, String>> kBaseStrings = _strings;
