/// Composed shop-notify email stored until send succeeds or admin marks done.
class PendingEmailDraft {
  const PendingEmailDraft({
    required this.subject,
    required this.content,
    required this.recipients,
  });

  final String subject;
  final String content;
  final List<String> recipients;

  String get recipientsLabel => recipients.join(', ');

  Map<String, dynamic> toMap() => {
        'subject': subject,
        'content': content,
        // Legacy field name kept for older pending docs.
        'message': content,
        'recipients': recipients,
      };

  factory PendingEmailDraft.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const PendingEmailDraft(subject: '', content: '', recipients: []);
    }
    final raw = map['recipients'];
    final recipients = <String>[];
    if (raw is List) {
      for (final e in raw) {
        final s = e.toString().trim();
        if (s.isNotEmpty) recipients.add(s);
      }
    } else if (raw is String && raw.trim().isNotEmpty) {
      recipients.addAll(ShopSettingsEmailParse.parse(raw));
    }
    final content = (map['content'] as String?)?.trim().isNotEmpty == true
        ? map['content'] as String
        : (map['message'] as String? ?? '');
    return PendingEmailDraft(
      subject: map['subject'] as String? ?? '',
      content: content,
      recipients: recipients,
    );
  }

  bool get isEmpty => subject.trim().isEmpty && content.trim().isEmpty;
}

/// Local helper so this file does not import shop_settings (avoids cycles in maps).
class ShopSettingsEmailParse {
  static List<String> parse(String raw) {
    return raw
        .split(RegExp(r'[,;\n\r]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
}
