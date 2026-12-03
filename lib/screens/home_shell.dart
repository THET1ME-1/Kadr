import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../l10n/strings.dart';
import '../services/app_prefs.dart';
import '../services/movie_repository.dart';
import '../services/movie_source.dart';
import '../services/notification_service.dart';
import '../services/social/social_controller.dart';
import '../services/store.dart';
import '../services/sync/webdav_service.dart';
import '../services/share_intent.dart';
import '../services/update_service.dart';
import '../services/youtube_service.dart';
import '../theme/app_theme.dart';
import '../widgets/fit_text.dart';
import '../widgets/floating_nav_bar.dart';
import '../widgets/update_sheet.dart';
import '../widgets/user_avatar.dart';
import 'about_screen.dart';
import 'discover_tab.dart';
import 'dropped_screen.dart';
import 'drawer_customize_screen.dart';
import 'library_tab.dart';
import 'lists_screen.dart';
import 'news_screen.dart';
import 'schedule_screen.dart';
import 'now_watching_screen.dart';
import 'series_screen.dart';
import 'settings_screen.dart';
import 'social/activity_screen.dart';
import 'social/for_you_screen.dart';
import 'social/my_profile_screen.dart';
import 'social/roulette_screen.dart';
import 'statistics_screen.dart';

/// Наблюдатель маршрутов — чтобы гасить клавиатуру при возврате на главную с
/// любого экрана (иначе Flutter восстанавливает фокус на поле поиска и
/// клавиатура «сама» всплывает).
final RouteObserver<ModalRoute<void>> appRouteObserver =
    RouteObserver<ModalRoute<void>>();

/// Главная оболочка: четыре вкладки снизу (как в референсе — Буду смотреть /
/// Просмотрено / Обзор / В кино) + выезжающее меню. Содержимое вкладок пока
/// заглушки: экраны наполняются на этапе интеграции TMDB (см. PLAN.md).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with RouteAware {
  int _index = 0;

  /// Мгновенный запрос — для локальной фильтрации библиотеки.
  String _query = '';

  /// Дебаунс-запрос — для сетевого поиска TMDB (Обзор/В кино); иначе набор
  /// текста на вкладках библиотеки дёргает поиск в скрытых лентах IndexedStack.
  String _netQuery = '';
  final _searchCtl = TextEditingController();
  Timer? _searchDebounce;
  LibraryViewMode _libMode = LibraryViewMode.list;

  @override
  void initState() {
    super.initState();
    _applyStartScreen();
    _loadViewMode();
    // Фоновая дозагрузка русских названий и постеров + проверка новых серий.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // «Поделиться» из YouTube: ссылка открывается в «Обзоре».
      ShareIntent.listen(_onShared);
      MovieRepository.instance.startEnrichSweep();
      await NotificationService.instance.init();
      // Разрешение на пуши больше не просим на старте — пуши по умолчанию
      // выключены, разрешение запрашивается при включении в настройках.
      // Не блокируем первый кадр — проверяем серии чуть позже.
      await Future<void>.delayed(const Duration(seconds: 2));
      await NotificationService.instance.checkNewEpisodes();
      // Новые выпуски циклов с YouTube: дописываются, о них плашка и пуш.
      await NotificationService.instance.checkYouTube();
      _checkForUpdate();
      // Тихая авто-синхронизация с WebDAV (если настроена и включена).
      WebdavService.instance.syncSilently();
      // Фоновая дозагрузка жанров/стран/длительности (для фильтров и статистики).
      await Future<void>.delayed(const Duration(seconds: 3));
      await MovieRepository.instance.backfillDetailsSweep();
      // Локализуем названия под язык интерфейса (фильмы + сериалы): дотягиваем
      // отсутствующие и пере-локализуем те, что в другом языке (после смены языка).
      await MovieRepository.instance.relocalizeTitlesSweep();
      // Выходит ли сериал и сколько серий вышло: от этого зависят «Финал» и
      // «Догнал» в ленте.
      await MovieRepository.instance.refreshAirSweep();
      // ВНИМАНИЕ: авто-чистку серий по структуре TMDB (pruneStructureSweep)
      // УБРАЛИ намеренно. Она удаляла реальные серии пользователя по НЕТОЧНОМУ
      // авто-совпадению названия с TMDB (enrichSeries ставит чужой tmdbId), и
      // делала это порциями на каждом запуске → «серии появляются и удаляются».
      // Никакого автоматического удаления серий больше нет.
    });
  }

  /// Тихая проверка обновления на GitHub при запуске: если версия новее —
  /// показываем нижнее меню обновления (как в ScoreMaster).
  Future<void> _checkForUpdate() async {
    try {
      final current = (await PackageInfo.fromPlatform()).version;
      final info = await UpdateService.checkForUpdate(current);
      if (!mounted || info == null) return;
      UpdateSheet.show(context, info, current);
    } catch (_) {/* молча */}
  }

  /// Открывает выбранный в настройках стартовый экран. Вкладки — сразу через
  /// _index; «Сейчас смотрю» — отдельный экран, открывается поверх «Просмотрено».
  void _applyStartScreen() {
    switch (AppPrefs.instance.startScreen) {
      case StartScreen.watchlist:
        _index = 0;
      case StartScreen.watched:
        _index = 1;
      case StartScreen.discover:
        _index = 2;
      case StartScreen.cinema:
        _index = 2; // «В кино» теперь часть объединённого «Обзора»
      case StartScreen.nowWatching:
        _index = 1;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NowWatchingScreen()));
        });
    }
  }

  Future<void> _loadViewMode() async {
    final raw = await Store.instance.getString('libViewMode');
    LibraryViewMode? m;
    for (final e in LibraryViewMode.values) {
      if (e.name == raw) {
        m = e;
        break;
      }
    }
    if (m != null && mounted) setState(() => _libMode = m!);
  }

  void _setViewMode(LibraryViewMode m) {
    setState(() => _libMode = m);
    Store.instance.setString('libViewMode', m.name);
  }

  /// Смена вкладки — сперва гасим клавиатуру (иначе она «висит» на новой вкладке).
  void _goTab(int i) {
    if (i != _index) HapticFeedback.selectionClick();
    _dismissKeyboard();
    setState(() => _index = i);
  }

  /// Поделились ссылкой на YouTube: она встаёт в поиск «Обзора», а там
  /// найденный цикл или ролик.
  void _onShared(String text) {
    if (!mounted || YouTubeService.parseLink(text) == null) return;
    _searchDebounce?.cancel();
    _searchCtl.text = text.trim();
    setState(() {
      _query = _searchCtl.text;
      _netQuery = _searchCtl.text;
      _index = 2;
    });
  }

  /// Из пустого локального поиска — переключиться на «Обзор» с тем же запросом.
  void _searchEverywhere() {
    _searchDebounce?.cancel();
    setState(() {
      _netQuery = _query;
      _index = 2;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) appRouteObserver.subscribe(this, route);
  }

  /// Вернулись на главную с любого экрана (карточка/настройки/сериал) — гасим
  /// клавиатуру, чтобы поле поиска не «оживало» само.
  @override
  void didPopNext() => _dismissKeyboard();

  void _dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _searchDebounce?.cancel();
    _searchCtl.dispose();
    super.dispose();
  }

  /// Поле поиска под шапкой — на всю ширину, со скруглёнными краями.
  Widget _searchField(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      // Слушаем сам контроллер: крестик «очистить» появляется/исчезает мгновенно,
      // не перестраивая вкладки. Тяжёлый rebuild (фильтр библиотеки + сетевой
      // поиск) запускает только отложенный setState ниже.
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _searchCtl,
        builder: (context, value, _) => TextField(
          controller: _searchCtl,
          onChanged: (v) {
            // Ключевое для отзывчивости: НЕ дёргаем setState на каждый символ.
            // Иначе на большой библиотеке лента «Просмотрено» пересобиралась на
            // каждую букву и блокировала UI-поток — набор «отставал» на секунды.
            // Локальный фильтр и сетевой поиск запускаем одним отложенным
            // rebuild'ом; само поле обновляется через контроллер, без setState.
            _searchDebounce?.cancel();
            _searchDebounce = Timer(const Duration(milliseconds: 280), () {
              if (mounted) {
                setState(() {
                  _query = v;
                  _netQuery = v;
                  // Ссылка на YouTube ищется в «Обзоре»: там цикл или ролик.
                  if (YouTubeService.parseLink(v) != null) _index = 2;
                });
              }
            });
          },
          textInputAction: TextInputAction.search,
          style: const TextStyle(fontFamily: AppTheme.bodyFont),
          decoration: InputDecoration(
            hintText: _index >= 2 ? tr('search_all_hint') : tr('search_hint'),
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _searchDebounce?.cancel();
                      _searchCtl.clear();
                      setState(() {
                        _query = '';
                        _netQuery = '';
                      });
                      FocusScope.of(context).unfocus();
                    },
                  ),
            filled: true,
            fillColor: scheme.surfaceContainerHigh,
            contentPadding: const EdgeInsets.symmetric(vertical: 4),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(30),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(30),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(30),
              borderSide: BorderSide(color: scheme.primary, width: 2),
            ),
          ),
        ),
      ),
    );
  }

  IconData _viewModeIcon(LibraryViewMode m) => switch (m) {
        LibraryViewMode.list => Icons.view_agenda_rounded,
        LibraryViewMode.posters => Icons.grid_view_rounded,
        LibraryViewMode.banners => Icons.view_carousel_rounded,
      };

  Widget _viewModeButton(BuildContext context) {
    return PopupMenuButton<LibraryViewMode>(
      icon: Icon(_viewModeIcon(_libMode)),
      tooltip: tr('view_mode'),
      onSelected: _setViewMode,
      itemBuilder: (context) => [
        for (final m in LibraryViewMode.values)
          PopupMenuItem(
            value: m,
            child: Row(
              children: [
                Icon(_viewModeIcon(m),
                    size: 20,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
                const SizedBox(width: 12),
                Text(tr(switch (m) {
                  LibraryViewMode.list => 'view_list',
                  LibraryViewMode.posters => 'view_posters',
                  LibraryViewMode.banners => 'view_banners',
                })),
                if (_libMode == m) ...[
                  const Spacer(),
                  Icon(Icons.check_rounded,
                      size: 18, color: Theme.of(context).colorScheme.primary),
                ],
              ],
            ),
          ),
      ],
    );
  }

  List<_Tab> get _tabs => [
        _Tab(tr('nav_watchlist'), Icons.bookmark_border_rounded,
            Icons.bookmark_rounded, Icons.playlist_add_rounded),
        _Tab(tr('nav_watched'), Icons.check_circle_outline_rounded,
            Icons.check_circle_rounded, Icons.visibility_rounded),
        _Tab(tr('nav_discover'), Icons.explore_outlined, Icons.explore_rounded,
            Icons.travel_explore_rounded),
        _Tab(tr('nav_profile'), Icons.person_outline_rounded,
            Icons.person_rounded, Icons.person_rounded),
      ];

  @override
  Widget build(BuildContext context) {
    // Вид нижнего меню меняется в настройках на лету.
    return ListenableBuilder(
      listenable: AppPrefs.instance,
      builder: (context, _) => _scaffold(context),
    );
  }

  Widget _scaffold(BuildContext context) {
    final tabs = _tabs;
    final onLibrary = _index == 0 || _index == 1;
    final floating = AppPrefs.instance.navStyle == NavStyle.floating;
    final showAdd = onLibrary && !AppPrefs.instance.tvActive;
    return Scaffold(
      // Плавающее меню висит над лентой: тело уходит под него, а списки
      // берут нижний отступ из MediaQuery (см. bottomListTail).
      extendBody: floating,
      appBar: AppBar(
        title: FitText(tabs[_index].title),
        actions: [
          if (onLibrary) _viewModeButton(context),
          // Настройки отделены от профиля, вход к ним держим под рукой.
          if (_index == 3) const SettingsButton(),
          const SizedBox(width: 8),
        ],
      ),
      drawer: _KadrDrawer(
        onSelectTab: _goTab,
      ),
      body: Column(
        children: [
          const _NewEpisodesBanner(),
          const _LimitBanner(),
          // На вкладке «Профиль» поле поиска не нужно.
          if (_index != 3) _searchField(context),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: [
                LibraryTab(
                    mode: LibraryMode.watchlist,
                    query: _query,
                    viewMode: _libMode,
                    onSearchEverywhere: _searchEverywhere),
                LibraryTab(
                    mode: LibraryMode.watched,
                    query: _query,
                    viewMode: _libMode,
                    onSearchEverywhere: _searchEverywhere),
                DiscoverTab(query: _netQuery),
                const MyProfileScreen(),
              ],
            ),
          ),
        ],
      ),
      // «+» только у классического меню, в плавающем её нет совсем.
      floatingActionButton: (showAdd && !floating)
          ? FloatingActionButton(
              onPressed: () => _goTab(2),
              shape: const CircleBorder(), // именно круг, а не M3-квадрат
              backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
              foregroundColor:
                  Theme.of(context).colorScheme.onSecondaryContainer,
              tooltip: tr('add'),
              child: const Icon(Icons.add_rounded),
            )
          : null,
      // Круглая «+» плавает по центру над нижней навигацией и не
      // перекрывает её кнопки.
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      bottomNavigationBar: ListenableBuilder(
        listenable: SocialController.instance,
        builder: (context, _) {
          final incoming = SocialController.instance.incomingCount;
          if (floating) {
            final me = SocialController.instance.user;
            return FloatingNavBar(
              selectedIndex: _index,
              onSelect: _goTab,
              items: [
                for (var i = 0; i < tabs.length; i++)
                  FloatingNavItem(
                    icon: tabs[i].icon,
                    selectedIcon: tabs[i].selectedIcon,
                    label: tabs[i].title,
                    // На вкладке профиля своя аватарка, если вошёл.
                    leading: (i == 3 && me != null)
                        ? UserAvatar(user: me, size: 26)
                        : null,
                    badge: i == 3 ? incoming : 0,
                  ),
              ],
            );
          }
          return NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _goTab,
            destinations: [
              for (var i = 0; i < tabs.length; i++)
                NavigationDestination(
                  // На иконке профиля — бейдж с числом входящих заявок.
                  icon: (i == 3 && incoming > 0)
                      ? Badge(label: Text('$incoming'), child: Icon(tabs[i].icon))
                      : Icon(tabs[i].icon),
                  selectedIcon: (i == 3 && incoming > 0)
                      ? Badge(
                          label: Text('$incoming'),
                          child: Icon(tabs[i].selectedIcon))
                      : Icon(tabs[i].selectedIcon),
                  label: tabs[i].title,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Tab {
  final String title;
  final IconData icon;
  final IconData selectedIcon;
  final IconData emptyIcon;
  const _Tab(this.title, this.icon, this.selectedIcon, this.emptyIcon);
}

/// Красивый in-app баннер о новой серии: иконка, название, «×» для закрытия,
/// тап — открыть сериал. Появляется/уходит с плавной анимацией высоты.
class _NewEpisodesBanner extends StatelessWidget {
  const _NewEpisodesBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: NotificationService.instance,
      builder: (context, _) {
        final inbox = NotificationService.instance.inbox;
        return AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: inbox.isEmpty
              ? const SizedBox(width: double.infinity)
              : _card(context, scheme, inbox),
        );
      },
    );
  }

  Widget _card(
      BuildContext context, ColorScheme scheme, List<NewEpisode> inbox) {
    final e = inbox.first;
    final more = inbox.length - 1;
    // Выпуск цикла с YouTube: свой значок и «Новый выпуск».
    final yt = e.tvShowId.startsWith('yt:');
    return Padding(
      key: ValueKey(e.key),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Material(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            final s = MovieRepository.instance.seriesById(e.tvShowId);
            NotificationService.instance.dismiss(e);
            if (s != null) {
              Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => SeriesScreen(series: s)));
            }
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: scheme.tertiary, shape: BoxShape.circle),
                  child: Icon(
                      yt ? Icons.smart_display_rounded : Icons.live_tv_rounded,
                      color: scheme.onTertiary,
                      size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        more > 0
                            ? trf('new_episodes_n', {'n': inbox.length})
                            : tr(yt ? 'yt_notif_title' : 'notif_new_ep_title'),
                        style: TextStyle(
                            fontFamily: AppTheme.displayFont,
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                            color: scheme.onTertiaryContainer),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${e.title} · ${e.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontSize: 13,
                            color: scheme.onTertiaryContainer
                                .withValues(alpha: 0.85)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  color: scheme.onTertiaryContainer,
                  tooltip: tr('close'),
                  onPressed: () => NotificationService.instance.dismiss(e),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Баннер об исчерпании суточного лимита kinopoisk.dev (200 запросов). Иначе
/// постеры/поиск просто перестают грузиться молча. Показывается только когда
/// выбран источник kinopoisk и лимит достигнут; кнопка — переключить на TMDB
/// (без лимита), после чего баннер сразу исчезает.
class _LimitBanner extends StatelessWidget {
  const _LimitBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge(
          [MovieRepository.instance, SourceController.instance]),
      builder: (context, _) {
        final show = MovieRepository.instance.limitHit &&
            SourceController.instance.source == MovieSource.kinopoisk;
        return AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !show
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Material(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                      child: Row(
                        children: [
                          Icon(Icons.hourglass_disabled_rounded,
                              color: scheme.onErrorContainer, size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              tr('kp_limit_hit'),
                              style: TextStyle(
                                  fontFamily: AppTheme.bodyFont,
                                  fontSize: 12.5,
                                  height: 1.25,
                                  color: scheme.onErrorContainer),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed: () => SourceController.instance
                                .setSource(MovieSource.tmdb),
                            child: Text(tr('kp_limit_switch')),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

/// Выезжающее меню в духе референса: шапка с именем приложения, разделы и
/// настройки.
class _KadrDrawer extends StatelessWidget {
  final ValueChanged<int> onSelectTab;
  const _KadrDrawer({required this.onSelectTab});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return NavigationDrawer(
      onDestinationSelected: (_) {},
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 36, 28, 20),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(Icons.local_movies_rounded,
                    color: scheme.onPrimaryContainer, size: 30),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tr('app_name'),
                      style: TextStyle(
                        fontFamily: AppTheme.displayFont,
                        fontWeight: FontWeight.w800,
                        fontSize: 24,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      tr('about_sub'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Пункты меню — в порядке и с видимостью из настроек (кастомизация).
        for (final item in AppPrefs.instance.drawerItems)
          _itemTile(context, item),
        const Divider(indent: 28, endIndent: 28, height: 24),
        _drawerTile(context, Icons.settings_rounded, tr('drawer_settings'), () {
          Navigator.pop(context);
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const SettingsScreen()),
          );
        }),
        _drawerTile(context, Icons.info_rounded, tr('drawer_about'), () {
          Navigator.pop(context);
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const AboutScreen()));
        }),
      ],
    );
  }

  Widget _itemTile(BuildContext context, DrawerItem item) {
    void go(Widget screen) {
      Navigator.pop(context);
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => screen));
    }

    final VoidCallback onTap = switch (item) {
      DrawerItem.search => () {
          Navigator.pop(context);
          onSelectTab(2);
        },
      DrawerItem.nowWatching => () => go(const NowWatchingScreen()),
      DrawerItem.activity => () => go(const ActivityScreen()),
      DrawerItem.roulette => () => go(const RouletteScreen()),
      DrawerItem.forYou => () => go(const ForYouScreen()),
      DrawerItem.schedule => () => go(const ScheduleScreen()),
      DrawerItem.news => () => go(const NewsScreen()),
      DrawerItem.stats => () => go(const StatisticsScreen()),
      DrawerItem.lists => () => go(const ListsScreen()),
      DrawerItem.dropped => () => go(const DroppedScreen()),
    };
    return _drawerTile(
        context, drawerItemIcon(item), tr(drawerItemLabelKey(item)), onTap);
  }

  Widget _drawerTile(
      BuildContext context, IconData icon, String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: ListTile(
        leading: Icon(icon),
        title: Text(label,
            style: const TextStyle(
                fontFamily: AppTheme.bodyFont, fontWeight: FontWeight.w600)),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        onTap: onTap,
      ),
    );
  }
}
