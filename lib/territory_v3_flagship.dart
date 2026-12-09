import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'activity_model.dart';
import 'theme/app_colors.dart';

const _v3Bg = AppColors.surface;
const _v3Surface = AppColors.surface;
const _v3Elevated = AppColors.surface;
const _v3Primary = AppColors.textPrimary;
const _v3Secondary = AppColors.textSecondary;
const _v3Green = Color(0xFF22C55E);
const _v3Amber = Color(0xFFF59E0B);
const _v3Blue = Color(0xFF38BDF8);

class V3FlagshipCard extends StatefulWidget {
  const V3FlagshipCard({super.key, required this.latest, required this.territoryCells, required this.coins, required this.onOpenMap});

  final Activity? latest;
  final int territoryCells;
  final int coins;
  final VoidCallback onOpenMap;

  @override
  State<V3FlagshipCard> createState() => _V3FlagshipCardState();
}

class _V3FlagshipCardState extends State<V3FlagshipCard> {
  static const _privacyKey = 'territory_v3_privacy_blur';
  bool _blur = true;

  @override
  void initState() {
    super.initState();
    _loadPrivacy();
  }

  Future<void> _loadPrivacy() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _blur = p.getBool(_privacyKey) ?? true);
  }

  Future<void> _setBlur(bool value) async {
    setState(() => _blur = value);
    final p = await SharedPreferences.getInstance();
    await p.setBool(_privacyKey, value);
  }

  String _distance() {
    final d = widget.latest?.distanceKm ?? 0;
    return d.toStringAsFixed(2);
  }

  String _pace() {
    final p = widget.latest?.avgPaceMinPerKm ?? 0;
    if (p <= 0) return '--:--';
    final m = p.floor();
    final s = ((p - m) * 60).round();
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _v3Bg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('FLAGSHIP TRACKING', style: TextStyle(color: _v3Secondary, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.4))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: _v3Green.withOpacity(.12), borderRadius: BorderRadius.circular(20)), child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.verified_rounded, size: 13, color: _v3Green), SizedBox(width: 4), Text('VERIFIED', style: TextStyle(color: _v3Green, fontSize: 9, fontWeight: FontWeight.w900))])),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _metric('LAST DISTANCE', '${_distance()} km')),
            Expanded(child: _metric('AVG PACE', '${_pace()} /km')),
            Expanded(child: _metric('COINS', widget.coins.toString())),
          ]),
          const SizedBox(height: 14),
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: _v3Surface, borderRadius: BorderRadius.circular(16)), child: Row(children: [
            const Icon(Icons.shield_outlined, color: _v3Blue, size: 20),
            const SizedBox(width: 10),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('PRIVACY FORTRESS', style: TextStyle(color: _v3Primary, fontSize: 11, fontWeight: FontWeight.w900)), SizedBox(height: 3), Text('Start/end points stay hidden by default.', style: TextStyle(color: _v3Secondary, fontSize: 10))])),
            Switch(value: _blur, onChanged: _setBlur, activeColor: _v3Blue),
          ])),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _insightCard()),
            const SizedBox(width: 10),
            Expanded(child: _territoryCard()),
          ]),
        ]),
      ),
    );
  }

  Widget _metric(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: const TextStyle(color: _v3Secondary, fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: .8)), const SizedBox(height: 4), Text(value, style: const TextStyle(color: _v3Primary, fontSize: 18, fontWeight: FontWeight.w900))]);

  Widget _insightCard() => Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: _v3Elevated, borderRadius: BorderRadius.circular(16)), child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('AI INSIGHT', style: TextStyle(color: _v3Secondary, fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: .8)), SizedBox(height: 7), Text('Track → Understand → Improve', style: TextStyle(color: _v3Primary, fontSize: 11, fontWeight: FontWeight.w800)), SizedBox(height: 4), Text('Insights stay observational and non-diagnostic.', style: TextStyle(color: _v3Secondary, fontSize: 9, height: 1.3))]));

  Widget _territoryCard() => InkWell(onTap: widget.onOpenMap, borderRadius: BorderRadius.circular(16), child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: _v3Elevated, borderRadius: BorderRadius.circular(16)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('TERRITORY', style: TextStyle(color: _v3Secondary, fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: .8)), const SizedBox(height: 7), Text('${widget.territoryCells}', style: const TextStyle(color: _v3Primary, fontSize: 20, fontWeight: FontWeight.w900)), const SizedBox(height: 2), const Text('verified cells • open map', style: TextStyle(color: _v3Secondary, fontSize: 9))])));
}
