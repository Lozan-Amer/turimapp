// AI-assisted (Claude), TUR-17. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../businesses/businesses_api.dart';
import '../services/services_api.dart';
import 'page_parts.dart';

/// Tells the customer that the appointment was booked, and repeats its details.
class BookedScreen extends StatelessWidget {
  const BookedScreen({
    required this.business,
    required this.service,
    required this.when,
    super.key,
  });

  final Business business;
  final Service service;

  /// The day and the time, in words.
  final String when;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: const PageBar(),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Icon(
                  Icons.check_circle,
                  size: 72,
                  color: theme.colorScheme.primary,
                ),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'התור נקבע!',
                    style: theme.textTheme.headlineLarge,
                    textAlign: TextAlign.center,
                  ),
                ),
                Card(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                        child: Text(
                          when,
                          style: theme.textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        child: Column(
                          spacing: 4,
                          children: [
                            Text(
                              business.name,
                              style: cardTitle,
                              textAlign: TextAlign.center,
                            ),
                            Text(
                              '${service.name}, ${durationText(service.minutes)}',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                  child: const Text('חזרה למסך הראשי'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
