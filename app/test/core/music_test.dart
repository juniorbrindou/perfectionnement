import 'package:flutter_test/flutter_test.dart';
import 'package:perfectionnement/state/sound.dart';

void main() {
  test('titre lisible d\'une musique', () {
    expect(Sound.trackTitle('assets/sons/musique/musique_1.mp3'), 'Musique 1');
    expect(Sound.trackTitle('assets/sons/musique/musique_chants_de_paix.mp3'), 'Chants de paix');
  });

  test('les cochées, ou toutes si aucune', () {
    const t = ['assets/sons/musique/musique_1.mp3', 'assets/sons/musique/musique_2.mp3'];
    expect(Sound.playlist(t, []), t);
    expect(Sound.playlist(t, ['musique_2.mp3']), [t[1]]);
    expect(Sound.playlist(t, ['disparue.mp3']), t);
  });

  testWidgets('les musiques incluses sont trouvées', (tester) async {
    final tracks = await Sound.findTracks();
    expect(tracks, contains('assets/sons/musique/musique_1.mp3'));
    expect(tracks.where((t) => t.endsWith('.import')), isEmpty);
  });
}
