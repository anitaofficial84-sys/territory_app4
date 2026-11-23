import 'package:flutter/material.dart';

class ProScreen extends StatelessWidget {
  const ProScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Territory Pro')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(Icons.workspace_premium_rounded, size: 54),
            const SizedBox(height: 12),
            const Center(child: Text('Pro',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900))),
            const SizedBox(height: 6),
            const Center(child: Text(
              'Deeper performance history and advanced insights',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            )),
            const SizedBox(height: 24),
            _feature(Icons.insights, '30 / 90 day performance windows'),
            _feature(Icons.route, 'Advanced path recommendations'),
            _feature(Icons.flag, 'Expanded challenge history'),
            _feature(Icons.watch, 'Wearable data architecture ready'),
            const SizedBox(height: 24),
            Card(child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(children: [
                const Text('Rs 599 / month',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                const Text('Billing is not connected yet.',
                    style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Billing gateway will be connected before launch.')),
                  ),
                  child: const Text('Continue'),
                ),
              ]),
            )),
          ],
        ),
      );

  Widget _feature(IconData icon, String text) =>
      Card(child: ListTile(leading: Icon(icon), title: Text(text)));
}
