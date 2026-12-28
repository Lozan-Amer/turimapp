// AI-assisted (Claude), TUR-13. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../auth/profile_api.dart';
import '../auth/session.dart';
import 'form_page.dart';

/// Finishes a sign-up that stopped before our server saved the name and role.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen(this.session, {super.key});

  final Session session;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _name = TextEditingController();
  final _businessName = TextEditingController();
  Role _role = Role.customer;

  @override
  void dispose() {
    _name.dispose();
    _businessName.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FormPage(
      title: 'עוד צעד אחד',
      fields: (submit) => [
        const Text('החשבון נוצר, אבל הפרטים עוד לא נשמרו אצלנו.'),
        RoleField(
          role: _role,
          onChanged: (role) => setState(() => _role = role),
        ),
        NameField(_name, onSubmit: _role == Role.owner ? null : submit),
        if (_role == Role.owner)
          BusinessNameField(_businessName, onSubmit: submit),
      ],
      submitLabel: 'שמירה',
      onSubmit: () => widget.session.createProfile(
        Profile(
          name: _name.text.trim(),
          role: _role,
          businessName: _role == Role.owner ? _businessName.text.trim() : null,
        ),
      ),
      footer: [
        TextButton(
          onPressed: widget.session.signOut,
          child: const Text('התנתקות'),
        ),
      ],
    );
  }
}
