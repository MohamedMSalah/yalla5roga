import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';

/// Builds localized Arabic and English WhatsApp group invitation messages
/// and official `wa.me` click-to-chat URLs.
///
/// Uses the backend-managed Google Drive APK download link (falling back to
/// `AppConstants.downloadUrl` only when backend metadata is unavailable).
/// Never embeds private phone numbers in the shared download URL or link text.
class GroupInviteMessageBuilder {
  const GroupInviteMessageBuilder._();

  static String resolveDownloadUrl(String? backendDownloadUrl) {
    final trimmed = backendDownloadUrl?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    return AppConstants.downloadUrl;
  }

  static String buildMessage({
    required String inviterName,
    required String groupName,
    required bool isArabic,
    String? downloadUrl,
  }) {
    final link = resolveDownloadUrl(downloadUrl);
    final inviter = inviterName.trim().isEmpty
        ? (isArabic ? 'صاحبك' : 'Your friend')
        : inviterName.trim();
    final group = groupName.trim();
    if (isArabic) {
      return [
        '🎉 يلا خروجة!',
        '$inviter عازمك تنضم لجروب $group على يلا خروجة.',
        'حمّل التطبيق وسجل بنفس رقم الموبايل اللي وصلك عليه الدعوة، وهتلاقي دعوتك مستنياك في الإشعارات.',
        link,
      ].join('\n');
    }
    return [
      '🎉 Join us on Yalla 5roga!',
      '$inviter invited you to join $group.',
      'Download Yalla 5roga and register using the phone number that received this invitation. Your invitation will be waiting in your notifications.',
      link,
    ].join('\n');
  }

  static Uri? buildWhatsAppUri({
    required String phone,
    required String message,
  }) {
    final canonical =
        PhoneNumberUtils.tryNormalizeEgyptian(phone) ??
        PhoneNumberUtils.normalizeInternationalOrLocal(phone);
    if (canonical == null || !canonical.startsWith('+')) return null;
    final digits = canonical.substring(1);
    if (!RegExp(r'^[1-9][0-9]{6,14}$').hasMatch(digits)) return null;
    return Uri.https('wa.me', '/$digits', {'text': message});
  }
}
