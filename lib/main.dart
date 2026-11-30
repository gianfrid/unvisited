import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'build_version.dart';
import 'host_channel.dart';
import 'l10n/app_strings.dart';
import 'storage/track_store.dart';
import 'ui/app_model.dart';
import 'ui/map_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final root = await _resolveStorageRoot();
  final cacheDir = await _resolveCacheRoot();
  final hostBuildTime = await _resolveHostBuildTime();
  final store = TrackStore(root);
  final model = AppModel(store);
  await model.load();
  _listenForSharedTracks(model);
  runApp(
    UnvisitedApp(
      model: model,
      cacheDir: cacheDir,
      versionFuture: AppVersion.resolve(hostBuildTime: hostBuildTime),
      locationSupported: locationSupportAvailable,
      // Photos are Android-only (the gallery export rides the Android
      // host channel); desktop (Linux via GeoClue2, macOS via CoreLocation)
      // has a location fix but no photo feature.
      photosSupported: Platform.isAndroid,
    ),
  );
}

/// Whether this platform can deliver a position at all. geolocator ships
/// Android/iOS/macOS/Windows/web implementations; desktop Linux has none,
/// but GeoClue2 over the system D-Bus serves the same role there (see
/// `GeocluePositionSource`), so every shipped platform has a location
/// source. Read once at startup: the platform cannot change at runtime.
final bool locationSupportAvailable = true;

/// App-private storage. Android: the host channel's `filesDir`.
/// Desktop: macOS uses `~/Library/Application Support` (writable because the
/// runner ships with the app sandbox off), Windows `%APPDATA%` (roaming app
/// data), Linux the XDG data home. Last resort: a local folder.
Future<Directory> _resolveStorageRoot() async {
  try {
    final path = await hostChannel.invokeMethod<String>('getFilesDir');
    if (path != null && path.isNotEmpty) {
      return Directory(path);
    }
  } on MissingPluginException {
    // no host implementation (desktop run): fall through to the platform
    // default below
  } on PlatformException {
    // host error: fall through, storage choice is not fatal
  }
  final env = Platform.environment;
  final home = env['HOME'];
  if (Platform.isMacOS && home != null) {
    return Directory('$home/Library/Application Support/unvisited');
  }
  if (Platform.isWindows) {
    // Neither HOME nor XDG_DATA_HOME exists on Windows; the roaming app
    // data dir is APPDATA (USERPROFILE fallback).
    final appData = env['APPDATA'] ??
        (env['USERPROFILE'] != null
            ? '${env['USERPROFILE']}/AppData/Roaming'
            : null);
    if (appData != null) return Directory('$appData/unvisited');
  }
  final dataHome =
      env['XDG_DATA_HOME'] ?? (home != null ? '$home/.local/share' : null);
  if (dataHome != null) return Directory('$dataHome/unvisited');
  return Directory('.unvisited'); // a last-resort folder next to the app
}

/// Cache directory for storing offline map tiles.
/// Android: uses the app's cache directory.
/// Desktop: macOS uses `~/Library/Caches`, Windows `%LOCALAPPDATA%`,
/// Linux the XDG cache home. Last resort: a local folder.
Future<Directory> _resolveCacheRoot() async {
  try {
    final path = await hostChannel.invokeMethod<String>('getCacheDir');
    if (path != null && path.isNotEmpty) {
      return Directory(path);
    }
  } on MissingPluginException {
    // no host implementation (desktop run): fall through to the platform
    // default below
  } on PlatformException {
    // host error: fall through, storage choice is not fatal
  }
  final env = Platform.environment;
  final home = env['HOME'];
  if (Platform.isMacOS && home != null) {
    return Directory('$home/Library/Caches/unvisited');
  }
  if (Platform.isWindows) {
    // Local (non-roaming) app data holds the tile cache.
    final localAppData = env['LOCALAPPDATA'] ??
        (env['USERPROFILE'] != null
            ? '${env['USERPROFILE']}/AppData/Local'
            : null);
    if (localAppData != null) return Directory('$localAppData/unvisited');
  }
  final cacheHome =
      env['XDG_CACHE_HOME'] ?? (home != null ? '$home/.cache' : null);
  if (cacheHome != null) return Directory('$cacheHome/unvisited');
  return Directory('.unvisited_cache'); // a last-resort folder next to the app
}

/// Build time baked into the app by the Android build: gradle reads the
/// latest commit's time, which an installed app cannot do at runtime.
/// Desktop runs have no host implementation; the git probe covers them.
Future<String?> _resolveHostBuildTime() async {
  try {
    return await hostChannel.invokeMethod<String?>('getBuildTime');
  } on MissingPluginException {
    return null; // desktop run: no host implementation
  } on PlatformException {
    return null; // host error: fall through, the version tag is not fatal
  }
}

void _listenForSharedTracks(AppModel model) {
  sharedChannel.setMethodCallHandler((call) async {
    if (call.method == 'sharedTrack') {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final path = args['path'] as String?;
      final name = args['name'] as String?;
      if (path != null) await model.importFromFile(path, name: name);
    }
  });
  // The channel only has a native side on Android; on desktop there is
  // nothing to listen for share intents, so a missing handler is expected.
  sharedChannel.invokeMethod('ready').catchError((_) {});
}

class UnvisitedApp extends StatelessWidget {
  const UnvisitedApp({
    super.key,
    required this.model,
    required this.cacheDir,
    this.versionFuture,
    this.locationSupported = false,
    this.photosSupported = false,
  });

  final AppModel model;
  final Directory cacheDir;
  final Future<String>? versionFuture;

  /// Whether the platform can deliver a position at all; see
  /// [locationSupportAvailable].
  final bool locationSupported;

  /// Whether the geotagged-photo feature exists on this platform
  /// (Android only; see `main`).
  final bool photosSupported;

  @override
  Widget build(BuildContext context) {
    // The language is a setting (Settings sheet), so the app root listens
    // to the model: changing it rebuilds MaterialApp with a new `locale`
    // and the whole tree re-resolves its strings. Null means "follow the
    // device".
    return AnimatedBuilder(
      animation: model,
      builder: (context, _) => MaterialApp(
        title: 'Unvisited',
        locale: model.locale,
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF4363D8),
          useMaterial3: true,
        ),
        darkTheme: ThemeData(
          colorSchemeSeed: const Color(0xFF4363D8),
          brightness: Brightness.dark,
          useMaterial3: true,
        ),
        themeMode: model.themeModeValue,
        // The app's own strings are looked up through AppStrings; the
        // delegate only makes MaterialApp resolve and expose the locale.
        // Material's built-in widget labels stay English (the app ships
        // without flutter_localizations), hence the _AnyLocale delegates:
        // Flutter's own Default* delegates only claim English, and a
        // supported locale they reject leaves the tree without
        // MaterialLocalizations - Scaffold's drawer and every Material
        // widget then fail to build.
        localizationsDelegates: const [
          _AnyLocaleMaterialDelegate(),
          _AnyLocaleWidgetsDelegate(),
          _AnyLocaleCupertinoDelegate(),
          _AppLocaleDelegate(),
        ],
        supportedLocales: AppStrings.supportedLocales,
        home: MapPage(
          model: model,
          cacheDir: cacheDir,
          versionFuture: versionFuture,
          locationSupported: locationSupported,
          photosSupported: photosSupported,
        ),
      ),
    );
  }
}

/// Exposes the resolved locale to the widget tree so `Localizations.localeOf`
/// (and therefore [AppStrings.ofContext]) returns the language the app
/// actually speaks, not the raw system locale.
///
/// A custom delegate instead of `flutter_localizations`' `GlobalMaterial-
/// Localizations`: the app's strings are its own (see AppStrings), and
/// pulling in the localization package for Material's built-in widget
/// labels would add a dependency for text the app never shows.
class _AppLocaleDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppLocaleDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppStrings.supported.containsKey(locale.languageCode);

  @override
  Future<AppStrings> load(Locale locale) async => AppStrings.of(locale);

  @override
  bool shouldReload(_AppLocaleDelegate old) => false;
}

/// Material's built-in labels for *any* locale: Flutter's
/// `DefaultMaterialLocalizations.delegate` claims English only, and a
/// locale it rejects drops MaterialLocalizations from the tree entirely
/// (Scaffold's drawer asserts). English labels for the framework's own
/// widgets are the accepted trade-off for not depending on
/// flutter_localizations; the app's text comes from [AppStrings].
class _AnyLocaleMaterialDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _AnyLocaleMaterialDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      DefaultMaterialLocalizations.load(locale);

  @override
  bool shouldReload(_AnyLocaleMaterialDelegate old) => false;
}

/// Widgets counterpart of [_AnyLocaleMaterialDelegate].
class _AnyLocaleWidgetsDelegate
    extends LocalizationsDelegate<WidgetsLocalizations> {
  const _AnyLocaleWidgetsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<WidgetsLocalizations> load(Locale locale) =>
      DefaultWidgetsLocalizations.load(locale);

  @override
  bool shouldReload(_AnyLocaleWidgetsDelegate old) => false;
}

/// Cupertino counterpart of [_AnyLocaleMaterialDelegate]: MaterialApp
/// appends Flutter's English-only Cupertino delegate itself, which would
/// otherwise warn (and leave CupertinoLocalizations missing) under a
/// non-English locale.
class _AnyLocaleCupertinoDelegate
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const _AnyLocaleCupertinoDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      DefaultCupertinoLocalizations.load(locale);

  @override
  bool shouldReload(_AnyLocaleCupertinoDelegate old) => false;
}
