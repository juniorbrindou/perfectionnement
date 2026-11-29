import 'dart:async';

import 'package:flutter/material.dart';

import '../../state/duel_online.dart';
import '../../state/salons.dart';
import '../../state/sound.dart';
import '../online/duel_match_screen.dart';
import '../toast.dart';

const _difficulties = {'lait': 'Lait', 'manne': 'Manne', 'solide': 'Solide'};

/// Défis directs reçus (PRD §6.4) : où que soit le joueur, une fenêtre lui propose d'accepter ou de
/// refuser. Accepté, la partie commence ; sans réponse, elle se ferme à la fin du délai.
class Challenges extends StatefulWidget {
  final GlobalKey<NavigatorState> navigator;
  final Widget child;

  const Challenges({super.key, required this.navigator, required this.child});

  @override
  State<Challenges> createState() => _ChallengesState();
}

class _ChallengesState extends State<Challenges> with WidgetsBindingObserver {
  final _subs = <StreamSubscription>[];
  bool _open = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subs
      ..add(DuelOnline.instance.onChallenge.listen(_received))
      ..add(DuelOnline.instance.onExcluded.listen((name) {
        final o = widget.navigator.currentState?.overlay;
        if (o != null && o.mounted) showToastOn(o, name.isEmpty ? 'Le Berger t’a retiré du salon.' : 'Le Berger t’a retiré du salon $name.');
      }));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      DuelOnline.instance.setForeground(state == AppLifecycleState.resumed);

  Future<void> _received(Challenge c) async {
    final context = widget.navigator.currentContext;
    // Déjà en partie ou devant un autre défi : refusé sans déranger le joueur.
    if (context == null || _open || DuelOnline.instance.matchId.isNotEmpty) {
      unawaited(Salons.refuseChallenge(c.matchId));
      return;
    }
    _open = true;
    Sound.instance.play('tonnerre');
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ChallengeDialog(c),
    );
    _open = false;
    if (accepted != true) {
      unawaited(Salons.refuseChallenge(c.matchId));
      return;
    }
    final duel = DuelOnline.instance;
    if (duel.searching) await duel.cancelSearch();
    final error = await duel.join(c.matchId);
    final nav = widget.navigator.currentState;
    if (nav == null || !nav.mounted) return;
    if (error != null) {
      final overlay = nav.overlay;
      if (overlay != null) showToastOn(overlay, error.contains('plus valable') || error.contains('annulée') ? 'Ce défi n’est plus valable.' : error);
      return;
    }
    await nav.push(MaterialPageRoute(builder: (_) => const DuelMatchScreen()));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ChallengeDialog extends StatefulWidget {
  final Challenge challenge;

  const _ChallengeDialog(this.challenge);

  @override
  State<_ChallengeDialog> createState() => _ChallengeDialogState();
}

class _ChallengeDialogState extends State<_ChallengeDialog> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (widget.challenge.left <= 0) {
        Navigator.pop(context, false);
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.challenge;
    return AlertDialog(
      title: Text('${c.from} te défie'),
      content: Text(
        'Duel dans le salon ${c.salon} : ${_difficulties[c.difficulty] ?? c.difficulty}, mise de ${c.stake} talents.\n\n'
        'Il te reste ${c.left.clamp(0, c.seconds)} s pour répondre.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Refuser')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Accepter')),
      ],
    );
  }
}
