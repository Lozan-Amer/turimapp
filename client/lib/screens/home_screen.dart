// AI-assisted (Claude), TUR-13. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../appointments/appointments_api.dart';
import '../auth/profile_api.dart';
import '../auth/session.dart';
import '../businesses/businesses_api.dart';
import '../diary/diary_api.dart';
import '../services/services_api.dart';
import '../working_hours/working_hours_api.dart';
import 'businesses_screen.dart';
import 'diary_screen.dart';
import 'my_appointments_screen.dart';
import 'services_screen.dart';
import 'working_hours_screen.dart';

/// The first screen after sign-in. Later stories fill it with real content.
class HomeScreen extends StatelessWidget {
  const HomeScreen(
    this.session,
    this.workingHours,
    this.services,
    this.businesses,
    this.diary,
    this.appointments, {
    super.key,
  });

  final Session session;
  final WorkingHoursApi workingHours;
  final ServicesApi services;
  final BusinessesApi businesses;
  final DiaryApi diary;
  final AppointmentsApi appointments;

  @override
  Widget build(BuildContext context) {
    final profile = session.profile!;
    return Scaffold(
      appBar: AppBar(
        title: const Text('TurimApp'),
        actions: [
          TextButton(onPressed: session.signOut, child: const Text('התנתקות')),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Text(
              'שלום ${profile.name}',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            if (profile.businessName case final businessName?)
              Text(
                businessName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            Text(switch (profile.role) {
              Role.owner => 'חשבון של בעל/ת עסק.',
              Role.customer => 'חשבון של לקוח/ה.',
            }),
            if (profile.role == Role.customer) ...[
              FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MyAppointmentsScreen(appointments),
                  ),
                ),
                child: const Text('התורים שלי'),
              ),
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => BusinessesScreen(businesses),
                  ),
                ),
                child: const Text('בחירת עסק'),
              ),
            ],
            if (profile.role == Role.owner) ...[
              FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => DiaryScreen(diary)),
                ),
                child: const Text('התורים של היום'),
              ),
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => WorkingHoursScreen(workingHours),
                  ),
                ),
                child: const Text('שעות עבודה'),
              ),
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ServicesScreen(services),
                  ),
                ),
                child: const Text('שירותים'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
