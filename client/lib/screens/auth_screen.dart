// AI-assisted (Claude), TUR-13. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../auth/profile_api.dart';
import '../auth/session.dart';
import 'form_page.dart';

enum _Mode { signIn, signUp, resetPassword }

/// Sign-in, sign-up and password reset. The email stays when switching.
class AuthScreen extends StatefulWidget {
  const AuthScreen(this.session, {super.key});

  final Session session;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _name = TextEditingController();
  final _businessName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  Role _role = Role.customer;
  _Mode _mode = _Mode.signIn;

  @override
  void dispose() {
    _name.dispose();
    _businessName.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final session = widget.session;
    final email = _email.text.trim();
    switch (_mode) {
      case _Mode.signIn:
        await session.signIn(email, _password.text);
      case _Mode.signUp:
        await session.signUp(
          email,
          _password.text,
          Profile(
            name: _name.text.trim(),
            role: _role,
            businessName: _role == Role.owner
                ? _businessName.text.trim()
                : null,
          ),
        );
      case _Mode.resetPassword:
        await session.sendPasswordReset(email);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('אם יש חשבון עם המייל הזה, נשלח אליו קישור לאיפוס.'),
          ),
        );
        _switchTo(_Mode.signIn);
    }
  }

  void _switchTo(_Mode mode) => setState(() => _mode = mode);

  Widget _link(String text, _Mode mode) =>
      TextButton(onPressed: () => _switchTo(mode), child: Text(text));

  @override
  Widget build(BuildContext context) {
    TextFormField emailField([VoidCallback? submit]) => TextFormField(
      controller: _email,
      decoration: const InputDecoration(labelText: 'מייל'),
      keyboardType: TextInputType.emailAddress,
      textDirection: TextDirection.ltr,
      autofillHints: const [AutofillHints.email],
      onFieldSubmitted: (_) => submit?.call(),
      validator: (value) => RegExp(r'^\S+@\S+\.\S+$').hasMatch(value!.trim())
          ? null
          : 'צריך כתובת מייל תקינה.',
    );
    TextFormField passwordField(VoidCallback submit) => TextFormField(
      controller: _password,
      decoration: InputDecoration(
        labelText: 'סיסמה',
        helperText: _mode == _Mode.signUp ? 'לפחות 8 תווים' : null,
      ),
      obscureText: true,
      onFieldSubmitted: (_) => submit(),
      textDirection: TextDirection.ltr,
      autofillHints: [
        _mode == _Mode.signUp
            ? AutofillHints.newPassword
            : AutofillHints.password,
      ],
      validator: (value) => switch (_mode) {
        _Mode.signUp when value!.length < 8 => 'צריך לפחות 8 תווים.',
        _ when value!.isEmpty => 'צריך למלא סיסמה.',
        _ => null,
      },
    );

    // The key gives each form its own state, so errors do not move with us.
    return switch (_mode) {
      _Mode.signIn => FormPage(
        key: const ValueKey(_Mode.signIn),
        title: 'התחברות ל-TurimApp',
        fields: (submit) => [emailField(), passwordField(submit)],
        submitLabel: 'התחברות',
        onSubmit: _submit,
        footer: [
          _link('אין לי חשבון, להרשמה', _Mode.signUp),
          _link('שכחתי סיסמה', _Mode.resetPassword),
        ],
      ),
      _Mode.signUp => FormPage(
        key: const ValueKey(_Mode.signUp),
        title: 'הרשמה ל-TurimApp',
        fields: (submit) => [
          RoleField(
            role: _role,
            onChanged: (role) => setState(() => _role = role),
          ),
          NameField(_name),
          if (_role == Role.owner) BusinessNameField(_businessName),
          emailField(),
          passwordField(submit),
        ],
        submitLabel: 'הרשמה',
        onSubmit: _submit,
        footer: [_link('יש לי חשבון, להתחברות', _Mode.signIn)],
      ),
      _Mode.resetPassword => FormPage(
        key: const ValueKey(_Mode.resetPassword),
        title: 'איפוס סיסמה',
        fields: (submit) => [emailField(submit)],
        submitLabel: 'שליחת קישור למייל',
        onSubmit: _submit,
        footer: [_link('חזרה להתחברות', _Mode.signIn)],
      ),
    };
  }
}
