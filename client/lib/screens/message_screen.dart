// AI-assisted (Claude), TUR-13. Needs human review.
import 'package:material_ui/material_ui.dart';

/// One message in the middle of the screen, for when there is nothing to show.
class MessageScreen extends StatelessWidget {
  const MessageScreen(this.message, {this.onRetry, this.onSignOut, super.key});

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              Text(message, textAlign: TextAlign.center),
              if (onRetry != null)
                FilledButton(
                  onPressed: onRetry,
                  child: const Text('לנסות שוב'),
                ),
              if (onSignOut != null)
                TextButton(onPressed: onSignOut, child: const Text('התנתקות')),
            ],
          ),
        ),
      ),
    );
  }
}
