// AI-assisted (Claude), TUR-35. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../appointments/appointments_api.dart';
import '../working_hours/working_hours_api.dart';
import 'load_page.dart';

/// A customer sees here the coming appointments, in all the businesses.
class MyAppointmentsScreen extends StatelessWidget {
  const MyAppointmentsScreen(this.api, {super.key});

  final AppointmentsApi api;

  @override
  Widget build(BuildContext context) => LoadPage(
    title: 'התורים שלי',
    load: api.load,
    builder: (context, appointments) => appointments.isEmpty
        ? const Center(child: Text('אין לך תורים קרובים.'))
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final appointment in appointments)
                Card(
                  child: ListTile(
                    title: Text(
                      'יום ${dayText(appointment.day)} בשעה ${appointment.starts}',
                    ),
                    subtitle: Text(
                      '${appointment.business}\n'
                      '${appointment.service}, עד ${appointment.ends}',
                    ),
                    isThreeLine: true,
                  ),
                ),
            ],
          ),
  );
}
