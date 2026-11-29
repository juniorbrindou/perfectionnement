import 'dart:convert';
import 'dart:io';

import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// Effets sonores et musique de fond (PRD §9), portés de scripts/sound.gd. Les deux se coupent
/// séparément ; les choix sont gardés sur le téléphone.
///
/// Les musiques sont les fichiers assets/sons/musique/musique_xx.mp3 : il suffit d'en ajouter un pour
/// qu'il apparaisse dans le profil. Le joueur coche ses préférées ; elles s'enchaînent au hasard
/// (aucune cochée : toutes).
///
/// Tant que [start] n'a pas été appelé (tests), tout est muet.
class Sound extends ChangeNotifier with WidgetsBindingObserver {
  static final instance = Sound();

  static const effects = ['carte', 'tic', 'juste', 'faux', 'victoire', 'defaite', 'feu', 'tonnerre'];
  static const _musicDir = 'assets/sons/musique/';
  static const _musicVolume = 0.18; // La musique reste discrète sous les effets.
  static const _voices = 6;

  bool effectsOn = true;
  bool musicOn = true;

  /// Musiques trouvées (chemins sous assets/), triées.
  List<String> tracks = [];

  /// Noms de fichier cochés par le joueur.
  List<String> favorites = [];

  /// Musique en cours.
  String current = '';

  bool _ready = false;
  bool _intro = false; // Animation de démarrage : la musique attend sa fin.
  final List<AudioPlayer> _players = [];
  AudioPlayer? _loop;
  int _next = 0;
  File? _file;

  /// À appeler une fois au lancement.
  Future<void> start() async {
    try {
      final dir = await getApplicationSupportDirectory();
      _file = File('${dir.path}/sons.json');
      if (await _file!.exists()) {
        final d = jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
        effectsOn = d['effets'] != false;
        musicOn = d['musique'] != false;
        favorites = [for (final f in (d['musiques'] as List? ?? const [])) '$f'];
      }
      tracks = await findTracks();
      // Les effets se superposent à la musique au lieu de la couper.
      await AudioPlayer.global.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
      for (var i = 0; i < _voices; i++) {
        _players.add(AudioPlayer());
      }
      _loop = AudioPlayer();
      // Une musique finie laisse place à une autre ; seule, elle reprend.
      await _loop!.setReleaseMode(ReleaseMode.stop);
      _loop!.onPlayerComplete.listen((_) => _playMusic());
      _ready = true;
      WidgetsBinding.instance.addObserver(this);
      notifyListeners();
      await _playMusic();
    } catch (e) {
      debugPrint('Sons indisponibles : $e');
    }
  }

  Future<void> play(String effect, {double volume = 0.8}) async {
    if (!_ready || !effectsOn || !effects.contains(effect)) return;
    final p = _players[_next];
    _next = (_next + 1) % _players.length;
    try {
      await p.stop();
      await p.play(AssetSource('sons/$effect.wav'), volume: volume);
    } catch (e) {
      debugPrint('Son $effect : $e');
    }
  }

  void beginIntro() {
    _intro = true;
    _loop?.stop();
  }

  void endIntro() {
    _intro = false;
    _playMusic();
  }

  void setEffects(bool on) {
    effectsOn = on;
    _save();
    notifyListeners();
    if (on) play('juste');
  }

  void setMusic(bool on) {
    musicOn = on;
    _save();
    notifyListeners();
    if (on) {
      _playMusic();
    } else {
      _loop?.stop();
    }
  }

  /// Les musique_xx.mp3 inclus dans l'application.
  static Future<List<String>> findTracks([AssetBundle? bundle]) async {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle ?? rootBundle);
    return [
      for (final a in manifest.listAssets())
        if (a.startsWith('${_musicDir}musique_') && RegExp(r'\.(mp3|ogg|wav)$').hasMatch(a)) a,
    ]..sort();
  }

  /// « musique_chants_de_paix.mp3 » → « Chants de paix », « musique_1.mp3 » → « Musique 1 ».
  static String trackTitle(String path) {
    final name = path.split('/').last.replaceFirst(RegExp(r'\.[a-z0-9]+$'), '').replaceFirst('musique_', '')
        .replaceAll('_', ' ').trim();
    if (int.tryParse(name) != null) return 'Musique $name';
    return name.isEmpty ? 'Musique' : name[0].toUpperCase() + name.substring(1);
  }

  bool isFavorite(String path) => favorites.contains(path.split('/').last);

  /// Musiques parmi lesquelles tirer : les cochées, ou toutes si aucune ne l'est.
  static List<String> playlist(List<String> tracks, List<String> favorites) {
    final chosen = tracks.where((t) => favorites.contains(t.split('/').last)).toList();
    return chosen.isEmpty ? tracks : chosen;
  }

  /// Coche ou décoche une musique ; une musique cochée se met à jouer tout de suite.
  void setFavorite(String path, bool on) {
    final file = path.split('/').last;
    favorites.remove(file);
    if (on) favorites.add(file);
    _save();
    notifyListeners();
    if (!musicOn) return;
    if (on) {
      _playMusic(path);
    } else if (current == path) {
      _playMusic();
    }
  }

  Future<void> _playMusic([String? path]) async {
    if (!_ready || !musicOn || _intro) return;
    final pool = playlist(tracks, favorites);
    if (pool.isEmpty) return;
    final others = pool.where((t) => t != current).toList();
    final next = path ?? (others.isEmpty ? pool.first : others[Random().nextInt(others.length)]);
    current = next;
    notifyListeners();
    try {
      await _loop!.stop();
      await _loop!.play(AssetSource(next.replaceFirst('assets/', '')), volume: _musicVolume);
    } catch (e) {
      debugPrint('Musique : $e');
    }
  }

  /// Rien ne joue quand le jeu est en arrière-plan.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _loop?.pause();
    } else if (state == AppLifecycleState.resumed && musicOn && !_intro) {
      _loop?.resume();
    }
  }

  Future<void> _save() async {
    try {
      await _file?.writeAsString(jsonEncode({'effets': effectsOn, 'musique': musicOn, 'musiques': favorites}), flush: true);
    } catch (e) {
      debugPrint('Réglages du son : $e');
    }
  }
}
