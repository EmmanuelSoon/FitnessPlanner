import 'package:fitness_planner/domain/insights/strength_progress.dart';

// ─── Verdict copy ────────────────────────────────────────────────────────
//
// The hero states the finding as a sentence, not a bare number: how many
// tracked lifts are moving, and which ones aren't. See plan 022's "Design"
// section for why — a number with a small label is exactly what this tab
// replaces.

/// [allStalled] means that no lift is progressing; some may be regressing.
enum VerdictKind { progressing, allStalled, insufficientData }

class Verdict {
  final VerdictKind kind;
  final String headline;
  final String detail;

  const Verdict({required this.kind, required this.headline, required this.detail});
}

const _kNumberWords = [
  'zero', 'one', 'two', 'three', 'four', 'five',
  'six', 'seven', 'eight', 'nine', 'ten',
];

String _countWord(int n) => n >= 0 && n < _kNumberWords.length ? _kNumberWords[n] : n.toString();

String _capitalize(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Joins [names] into a natural-language list: "A", "A and B", or
/// "A, B, and N more" beyond two — a hero sentence should stay a sentence,
/// not enumerate an entire ledger.
String _joinNames(List<String> names) {
  if (names.length == 1) return names.first;
  if (names.length == 2) return '${names[0]} and ${names[1]}';
  return '${names[0]}, ${names[1]}, and ${names.length - 2} more';
}

String _regressingDetail(List<LiftProgress> regressing) {
  final names = _joinNames([for (final l in regressing) l.exerciseName]);
  return '$names ${regressing.length == 1 ? 'is' : 'are'} trending down.';
}

/// The tab's hero finding: how many of [ranked]'s lifts are progressing, and
/// which ones aren't — regressing lifts are named ahead of merely-holding
/// ones, since a decline is more urgent to flag than a plateau.
Verdict computeVerdict(List<LiftProgress> ranked) {
  if (ranked.isEmpty) {
    return const Verdict(
      kind: VerdictKind.insufficientData,
      headline: 'Not enough data yet.',
      detail: "Log four sessions of a lift and it'll show up here.",
    );
  }

  final moving = ranked.where((l) => l.status == LiftStatus.progressing).toList();
  final regressing = ranked.where((l) => l.status == LiftStatus.regressing).toList();
  if (moving.isEmpty && regressing.isNotEmpty) {
    return Verdict(
      kind: VerdictKind.allStalled,
      headline: 'Nothing is moving up.',
      detail: _regressingDetail(regressing),
    );
  }
  if (moving.isEmpty) {
    return const Verdict(
      kind: VerdictKind.allStalled,
      headline: 'Nothing has moved in six weeks.',
      detail: 'Your last few sessions repeated the same weights.',
    );
  }

  final holding = ranked.where((l) => l.status == LiftStatus.holding).toList();
  final total = ranked.length;

  final headline = '${_capitalize(_countWord(moving.length))} of ${_countWord(total)} '
      'lift${total == 1 ? '' : 's'} ${moving.length == 1 ? 'is' : 'are'} moving.';

  final String detail;
  if (regressing.isNotEmpty) {
    detail = _regressingDetail(regressing);
  } else if (holding.isNotEmpty) {
    final names = _joinNames([for (final l in holding) l.exerciseName]);
    detail = "$names ${holding.length == 1 ? "hasn't" : "haven't"} moved in six weeks.";
  } else {
    detail = 'Keep it up.';
  }

  return Verdict(kind: VerdictKind.progressing, headline: headline, detail: detail);
}
