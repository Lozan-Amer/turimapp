// AI-assisted (Claude), TUR-10. Needs human review.
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const TurimApp());
}

/// Placeholder screen, so that CI has something real to check.
class TurimApp extends StatelessWidget {
  const TurimApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'TurimApp',
      home: Scaffold(body: Center(child: Text('TurimApp'))),
    );
  }
}
