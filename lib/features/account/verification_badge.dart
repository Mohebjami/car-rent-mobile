import '../../core/ui.dart';

class VerificationBadge extends StatelessWidget {
  final Json user;
  const VerificationBadge(this.user, {super.key});

  @override
  Widget build(BuildContext context) {
    final status =
        user['verification_status'] ??
        (user['verified'] == true
            ? 'verified'
            : user['identity_uploaded'] == true
            ? 'pending'
            : 'unverified');
    final (label, icon, color) = switch (status) {
      'verified' => (
        'Verified',
        Icons.verified_rounded,
        AppColors.successColor,
      ),
      'pending' => ('Pending', Icons.schedule_rounded, AppColors.warningColor),
      'rejected' => ('Reject', Icons.cancel_rounded, AppColors.errorColor),
      _ => ('Un Verified', Icons.shield_outlined, context.muted),
    };
    final accent = context.dark
        ? Color.lerp(color, AppColors.darkText, .42)!
        : color;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: StadiumBorder(
          side: BorderSide(color: accent.withValues(alpha: .22)),
        ),
        color: accent.withValues(alpha: .09),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: accent),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                context.t(label),
                style: TextStyle(
                  color: accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
