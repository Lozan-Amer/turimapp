// AI-assisted (Claude), TUR-34. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../auth/session.dart';
import 'form_page.dart';

/// Asks an owner who signed up before TUR-34 for the name of the business.
class BusinessNameScreen extends StatefulWidget {
  const BusinessNameScreen(this.session, {super.key});

  final Session session;

  @override
  State<BusinessNameScreen> createState() => _BusinessNameScreenState();
}

class _BusinessNameScreenState extends State<BusinessNameScreen> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FormPage(
      title: 'איך קוראים לעסק?',
      fields: (submit) => [
        const Text('השם הזה יופיע ללקוחות ברשימת העסקים.'),
        BusinessNameField(_name, onSubmit: submit),
      ],
      submitLabel: 'שמירה',
      onSubmit: () => widget.session.nameBusiness(_name.text.trim()),
      footer: [
        TextButton(
          onPressed: widget.session.signOut,
          child: const Text('התנתקות'),
        ),
      ],
    );
  }
}
