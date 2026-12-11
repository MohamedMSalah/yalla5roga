import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';

abstract final class DeclineInvitationDialog {
  static Future<bool> show(BuildContext context) async {
    final l10n = context.l10n;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.declineInvitationTitle),
            content: Text(l10n.declineInvitationMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(l10n.decline),
              ),
            ],
          ),
        ) ??
        false;
  }
}
