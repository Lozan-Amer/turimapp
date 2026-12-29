// AI-assisted (Claude), TUR-20. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../appointments/appointments_api.dart';
import 'free_times_screen.dart';
import 'load_page.dart';

/// A customer chooses here a new time for an appointment. Closes with the new
/// time in words, or with nothing when the appointment did not move.
class MoveAppointmentScreen extends StatelessWidget {
  const MoveAppointmentScreen(this.api, this.appointment, {super.key});

  final AppointmentsApi api;
  final MyAppointment appointment;

  @override
  Widget build(BuildContext context) {
    final now = whenText(appointment.day, appointment.starts);
    return LoadPage(
      title: 'שינוי מועד',
      load: () => api.loadFreeTimes(appointment.id),
      builder: (context, days) => ChooseTime(
        days: days,
        reload: () => api.loadFreeTimes(appointment.id),
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(
              '${appointment.service}, ${appointment.business}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text('המועד עכשיו: $now. הוא נשמר עד שהשינוי מצליח.'),
          ],
        ),
        actionLabel: 'שינוי המועד',
        notDone: 'והתור נשאר במועד הקודם',
        action: (day, time) => api.move(appointment.id, day, time),
        onDone: (day, time) => Navigator.of(context).pop(whenText(day, time)),
      ),
    );
  }
}
