// AI-assisted (Claude), TUR-34 and TUR-16. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../businesses/businesses_api.dart';
import '../services/services_api.dart';
import 'free_times_screen.dart';
import 'load_page.dart';
import 'page_parts.dart';

/// A customer chooses here the business to book an appointment in.
class BusinessesScreen extends StatelessWidget {
  const BusinessesScreen(this.api, {super.key});

  final BusinessesApi api;

  @override
  Widget build(BuildContext context) => LoadPage(
    title: 'בחירת עסק',
    load: api.load,
    builder: (context, businesses) => businesses.isEmpty
        ? const EmptyList(Icons.storefront_outlined, 'עוד אין עסקים באפליקציה.')
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final business in businesses)
                _ChoiceCard(
                  icon: Icons.storefront_outlined,
                  title: business.name,
                  open: (_) => BusinessScreen(api, business),
                ),
            ],
          ),
  );
}

/// The business that the customer chose. The next choice is a service.
class BusinessScreen extends StatelessWidget {
  const BusinessScreen(this.api, this.business, {super.key});

  final BusinessesApi api;
  final Business business;

  @override
  Widget build(BuildContext context) => LoadPage(
    title: business.name,
    load: () => api.loadServices(business),
    builder: (context, services) => services.isEmpty
        ? const EmptyList(
            Icons.storefront_outlined,
            'העסק עוד לא הוסיף שירותים.',
          )
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'לאיזה שירות לקבוע תור?',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              for (final service in services)
                _ChoiceCard(
                  title: service.name,
                  subtitle: durationText(service.minutes),
                  open: (_) => FreeTimesScreen(api, business, service),
                ),
            ],
          ),
  );
}

/// One choice in a list. A tap opens the next screen.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.title,
    required this.open,
    this.subtitle,
    this.icon,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final WidgetBuilder open;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: icon == null
          ? null
          : Icon(icon, size: 28, color: Theme.of(context).colorScheme.primary),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: const Icon(Icons.chevron_right),
      onTap: () =>
          Navigator.of(context).push(MaterialPageRoute<void>(builder: open)),
    ),
  );
}
