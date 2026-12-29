// AI-assisted (Claude), TUR-35, TUR-21 and TUR-20. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../appointments/appointments_api.dart';
import 'action_dialog.dart';
import 'free_times_screen.dart';
import 'load_page.dart';
import 'move_appointment_screen.dart';

/// A customer sees here the coming appointments, in all the businesses, and
/// can move or cancel them.
class MyAppointmentsScreen extends StatefulWidget {
  const MyAppointmentsScreen(this.api, {super.key});

  final AppointmentsApi api;

  @override
  State<MyAppointmentsScreen> createState() => _MyAppointmentsScreenState();
}

class _MyAppointmentsScreenState extends State<MyAppointmentsScreen> {
  /// A new key makes [LoadPage] start over and load the list again.
  Key _page = UniqueKey();

  Future<void> _move(MyAppointment appointment) async {
    final movedTo = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => MoveAppointmentScreen(widget.api, appointment),
      ),
    );
    if (!mounted) return;
    if (movedTo != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('התור עבר ל$movedTo.')));
    }
    // Also without a move, because the answer may have been lost on the way.
    setState(() => _page = UniqueKey());
  }

  Future<void> _cancel(MyAppointment appointment) async {
    var tried = false;
    final cancelled = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ActionDialog(
        title: 'לבטל את התור?',
        actionLabel: 'ביטול התור',
        dismissLabel: 'חזרה',
        action: () {
          tried = true;
          return widget.api.cancel(appointment.id);
        },
        child: Text(
          '${appointment.service}, ${appointment.business}\n'
          '${_whenText(appointment)}\n\n'
          'השעה תתפנה ללקוחות אחרים.',
        ),
      ),
    );
    if (!mounted) return;
    if (cancelled == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('התור בוטל.')));
    }
    // Also after a failure: the list on the screen may be old, or the answer
    // was lost after the server already cancelled.
    if (tried) setState(() => _page = UniqueKey());
  }

  @override
  Widget build(BuildContext context) => LoadPage(
    key: _page,
    title: 'התורים שלי',
    load: widget.api.load,
    builder: (context, appointments) => appointments.isEmpty
        ? const Center(child: Text('אין לך תורים קרובים.'))
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'אפשר לשנות מועד או לבטל עד 10:00 בבוקר ביום התור. '
                'בתור שמתחיל לפני 10:00 אפשר עד שהוא מתחיל.',
              ),
              const SizedBox(height: 8),
              for (final appointment in appointments) _card(appointment),
            ],
          ),
  );

  Widget _card(MyAppointment appointment) => Card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          title: Text(_whenText(appointment)),
          subtitle: Text(
            '${appointment.business}\n'
            '${appointment.service}, עד ${appointment.ends}',
          ),
          isThreeLine: true,
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
          child: appointment.canChange
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    if (!appointment.canMove)
                      const Text(
                        'העסק כבר לא מציע את השירות הזה, אז אי אפשר לשנות מועד '
                        'באפליקציה. התור עצמו נשאר, ואפשר לבטל אותו.',
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (appointment.canMove)
                          OutlinedButton(
                            onPressed: () => _move(appointment),
                            child: const Text('שינוי מועד'),
                          ),
                        OutlinedButton(
                          onPressed: () => _cancel(appointment),
                          child: const Text('ביטול התור'),
                        ),
                      ],
                    ),
                  ],
                )
              : const Text(
                  'כבר אי אפשר לשנות או לבטל באפליקציה. צריך לפנות לעסק.',
                ),
        ),
      ],
    ),
  );
}

/// A time such as יום שלישי 29.12 בשעה 09:00.
String _whenText(MyAppointment appointment) =>
    whenText(appointment.day, appointment.starts);
