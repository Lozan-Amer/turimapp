// AI-assisted (Claude), TUR-17. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../businesses/businesses_api.dart';
import '../services/services_api.dart';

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
      appBar: AppBar(),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            spacing: 8,
            children: [
              Icon(
                Icons.check_circle_outline,
                size: 64,
                color: theme.colorScheme.primary,
              ),
              Semantics(
                liveRegion: true,
                child: Text(
                  'התור נקבע!',
                  style: theme.textTheme.headlineMedium,
                ),
              ),
              Text(business.name, style: theme.textTheme.titleMedium),
              Text('${service.name}, ${durationText(service.minutes)}'),
              Text(when, style: theme.textTheme.titleMedium),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () =>
                    Navigator.of(context).popUntil((route) => route.isFirst),
                child: const Text('חזרה למסך הראשי'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
