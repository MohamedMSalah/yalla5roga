import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/connection_indicator.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';

class OutingChatConnectionStatus extends StatelessWidget {
  const OutingChatConnectionStatus({
    super.key,
    required this.chat,
    required this.outingId,
  });

  final OutingChatProvider chat;
  final String outingId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: ConnectionIndicator(
        connected: chat.isRoomConnected(outingId),
        reconnecting: chat.isRoomReconnecting(outingId),
        label: chat.isRoomConnected(outingId)
            ? l10n.chatConnected
            : chat.isRoomReconnecting(outingId)
            ? l10n.chatReconnecting
            : l10n.chatOffline,
      ),
    );
  }
}
