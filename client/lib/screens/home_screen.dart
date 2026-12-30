// AI-assisted (Claude), TUR-13. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../appointments/appointments_api.dart';
import '../auth/profile_api.dart';
import '../auth/session.dart';
import '../businesses/businesses_api.dart';
import '../diary/diary_api.dart';
import '../services/services_api.dart';
import '../theme.dart';
import '../working_hours/working_hours_api.dart';
import 'businesses_screen.dart';
import 'diary_screen.dart';
import 'my_appointments_screen.dart';
import 'page_parts.dart';
import 'services_screen.dart';
import 'working_hours_screen.dart';

/// The first screen after sign-in. Everything else opens from here.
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
    final texts = Theme.of(context).textTheme;
    void open(Widget screen) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen));
    return Scaffold(
      appBar: PageBar(
        title: 'TurimApp',
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: session.signOut,
            child: const Text('התנתקות'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: contentWidth),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const SizedBox(height: 16),
              Text('שלום ${profile.name}', style: texts.headlineLarge),
              const SizedBox(height: 8),
              if (profile.businessName case final businessName?)
                Text(businessName, style: texts.titleMedium),
              Text(switch (profile.role) {
                Role.owner => 'חשבון של בעל/ת עסק.',
                Role.customer => 'חשבון של לקוח/ה.',
              }),
              const SizedBox(height: 24),
              ...switch (profile.role) {
                Role.customer => [
                  _HomeCard(
                    icon: Icons.calendar_month_outlined,
                    title: 'התורים שלי',
                    subtitle: 'לראות, לשנות מועד או לבטל',
                    onTap: () => open(MyAppointmentsScreen(appointments)),
                  ),
                  _HomeCard(
                    icon: Icons.storefront_outlined,
                    highlighted: true,
                    title: 'קביעת תור',
                    subtitle: 'בוחרים עסק, שירות ושעה',
                    onTap: () => open(BusinessesScreen(businesses)),
                  ),
                ],
                Role.owner => [
                  _HomeCard(
                    icon: Icons.calendar_month_outlined,
                    highlighted: true,
                    title: 'יומן התורים',
                    subtitle: 'מי מגיע היום ובימים הבאים',
                    onTap: () => open(DiaryScreen(diary)),
                  ),
                  _HomeCard(
                    icon: Icons.schedule,
                    title: 'שעות עבודה',
                    subtitle: 'מתי העסק פתוח בכל יום',
                    onTap: () => open(WorkingHoursScreen(workingHours)),
                  ),
                  _HomeCard(
                    icon: Icons.list_alt,
                    title: 'שירותים',
                    subtitle: 'מה אפשר לקבוע, וכמה זמן זה לוקח',
                    onTap: () => open(ServicesScreen(services)),
                  ),
                ],
              },
            ],
          ),
        ),
      ),
    );
  }
}

/// One thing that can be done from the home screen.
class _HomeCard extends StatelessWidget {
  const _HomeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final onCard = highlighted ? colors.onSecondary : colors.onPrimary;
    return Card(
      color: highlighted ? colors.secondary : colors.primary,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 14,
        ),
        horizontalTitleGap: 18,
        textColor: onCard,
        iconColor: onCard,
        leading: Icon(icon, size: 30),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
