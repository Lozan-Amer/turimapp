// AI-assisted (Claude), TUR-13. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../auth/profile_api.dart';
import 'page_parts.dart';

/// The shared frame of the forms: a title, fields, a message and one button.
class FormPage extends StatefulWidget {
  const FormPage({
    required this.title,
    required this.fields,
    required this.submitLabel,
    required this.onSubmit,
    this.footer = const [],
    super.key,
  });

  final String title;

  /// Builds the fields. The last one calls `submit` when Enter is pressed.
  final List<Widget> Function(VoidCallback submit) fields;
  final String submitLabel;

  /// Runs when every field is valid. An [AppError] from it is shown.
  final Future<void> Function() onSubmit;
  final List<Widget> footer;

  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit();
    } on AppError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: const PageBar(title: 'TurimApp'),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Form(
              key: _form,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    Text(
                      widget.title,
                      style: theme.textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                    ...widget.fields(_submit),
                    if (_error != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Text(_busy ? 'רק רגע…' : widget.submitLabel),
                    ),
                    ...widget.footer,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class NameField extends StatelessWidget {
  const NameField(this.controller, {this.onSubmit, super.key});

  final TextEditingController controller;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      decoration: const InputDecoration(labelText: 'שם'),
      autofillHints: const [AutofillHints.name],
      maxLength: 80,
      onFieldSubmitted: (_) => onSubmit?.call(),
      validator: (value) => value!.trim().isEmpty ? 'צריך למלא שם.' : null,
    );
  }
}

/// The name of the business, as customers see it (TUR-34).
class BusinessNameField extends StatelessWidget {
  const BusinessNameField(this.controller, {this.onSubmit, super.key});

  final TextEditingController controller;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      decoration: const InputDecoration(
        labelText: 'שם העסק',
        hintText: 'למשל: המספרה של דנה',
      ),
      autofillHints: const [AutofillHints.organizationName],
      maxLength: 80,
      onFieldSubmitted: (_) => onSubmit?.call(),
      validator: (value) =>
          value!.trim().isEmpty ? 'צריך למלא את שם העסק.' : null,
    );
  }
}

class RoleField extends StatelessWidget {
  const RoleField({required this.role, required this.onChanged, super.key});

  final Role role;
  final ValueChanged<Role> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<Role>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: Role.customer, label: Text('לקוח/ה')),
        ButtonSegment(value: Role.owner, label: Text('בעל/ת עסק')),
      ],
      selected: {role},
      onSelectionChanged: (selected) => onChanged(selected.single),
    );
  }
}
