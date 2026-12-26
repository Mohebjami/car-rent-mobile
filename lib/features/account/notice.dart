import '../../core/ui.dart';

class Notice {
  final String body;
  final DateTime time;
  final String? inquiry;
  Notice(Json row)
    : body = row['body'],
      time = localTime(row['created_at']),
      inquiry = row['inquiry'];

  late final booking = RegExp(
    r'^(?:Booking|Rental|Reservation|New message on booking|Owner payment recorded for booking|Refund processed for) #(\d+)',
  ).firstMatch(body)?.group(1);
  late final isMessage =
      inquiry != null || body.startsWith('New message on booking');
  late final group = isMessage
      ? 'Messages'
      : booking != null
      ? 'Bookings'
      : 'Updates';

  bool get isVerification =>
      body.startsWith('Your owner account has been verified') ||
      body.startsWith('Your verification was rejected') ||
      body.startsWith('Your owner verification has been revoked');

  String? get destination {
    if (isVerification) return '/profile';
    if (inquiry != null) return '/inquiries/$inquiry';
    if (booking != null) {
      return isMessage ? '/messages/$booking' : '/booking/$booking';
    }
    if (body.startsWith('Support replied to ticket')) return '/support';
    if (body.startsWith('Your listing #')) return '/owner';
    return null;
  }

  (String, IconData, Color) get style {
    if (isVerification) {
      return (
        'Verification',
        Icons.verified_user_outlined,
        AppColors.mainColor,
      );
    }
    if (isMessage) {
      return ('New message', Icons.forum_outlined, AppColors.messageColor);
    }
    if (body.startsWith('Rental #')) {
      return (
        'Rental reminder',
        Icons.schedule_rounded,
        AppColors.warningColor,
      );
    }
    if (body.startsWith('Support replied')) {
      return (
        'Customer support',
        Icons.headset_mic_outlined,
        AppColors.mainColor,
      );
    }
    if (booking == null) {
      return ('Announcement', Icons.campaign_outlined, AppColors.mainColor);
    }
    if (body.contains('cancelled') || body.contains('expired')) {
      return ('Booking update', Icons.event_busy_rounded, AppColors.errorColor);
    }
    if (body.contains('paid') ||
        body.contains('payment') ||
        body.contains('collect') ||
        body.contains('Refund')) {
      return (
        'Payment',
        Icons.account_balance_wallet_outlined,
        AppColors.successColor,
      );
    }
    return (
      'Booking update',
      Icons.event_available_rounded,
      AppColors.mainColor,
    );
  }

  String description(BuildContext c) {
    final parts = body.split(' · ');
    if (booking != null && parts.length == 3) {
      final action = parts[1];
      final text = switch (action) {
        'collect' => 'Payment received',
        'confirm' => 'Reservation confirmed',
        'activate' => 'Rental started',
        'complete' => 'Rental completed',
        'cancel' => 'Reservation cancelled',
        'approve extension' => 'Extension approved',
        'decline extension' => 'Extension declined',
        'extend' => 'Extension requested',
        'refund cash' => 'Refund issued',
        _ => action,
      };
      return "${c.t('Booking')} #$booking · ${c.t(text)}";
    }
    return c.t(body);
  }
}
