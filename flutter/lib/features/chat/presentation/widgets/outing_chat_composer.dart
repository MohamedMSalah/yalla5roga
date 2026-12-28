import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class MessageComposer extends StatelessWidget {
  const MessageComposer({
    super.key,
    required this.closed,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.chatClosedLabel,
    required this.chatClosedHint,
    required this.onSend,
    this.busy = false,
    this.onCancelEdit,
    this.onMention,
    this.mentionMenuOpen = false,
  });

  final bool closed, busy, mentionMenuOpen;
  final VoidCallback? onCancelEdit, onMention;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText, chatClosedLabel, chatClosedHint;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final outerDirection = Directionality.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
        boxShadow: AppShadows.card(context.palette.shadow),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: Responsive.padding(horizontal: 12, vertical: 10),
          child: closed
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: 18,
                          color: context.palette.textSecondary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(
                          child: Text(
                            chatClosedLabel,
                            style: context.texts.titleSmall,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      chatClosedHint,
                      textAlign: TextAlign.center,
                      style: context.texts.bodySmall?.copyWith(
                        color: context.palette.textSecondary,
                      ),
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onCancelEdit != null)
                      Row(
                        children: [
                          Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: context.palette.brandStrong,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              context.l10n.editMessage,
                              style: context.texts.labelLarge,
                            ),
                          ),
                          IconButton(
                            tooltip: context.l10n.cancel,
                            onPressed: onCancelEdit,
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: controller,
                      builder: (context, value, _) {
                        final showCounter = value.text.length > 1800;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  AnimatedBuilder(
                                    animation: focusNode,
                                    builder: (context, child) => Container(
                                      decoration: BoxDecoration(
                                        color: context.palette.background,
                                        borderRadius: BorderRadius.circular(24),
                                        border: Border.all(
                                          color: focusNode.hasFocus
                                              ? context.colors.primary
                                              : context.palette.border,
                                          width: focusNode.hasFocus ? 2 : 1,
                                        ),
                                      ),
                                      child: child,
                                    ),
                                    child: Row(
                                      // Fixed physical LEFT position for @ in both Arabic and English.
                                      textDirection: TextDirection.ltr,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Semantics(
                                          button: true,
                                          toggled: mentionMenuOpen,
                                          label: context.l10n.mentionSomeone,
                                          child: IconButton(
                                            key: const ValueKey(
                                              'chat_mention_button',
                                            ),
                                            tooltip:
                                                context.l10n.mentionSomeone,
                                            style: IconButton.styleFrom(
                                              minimumSize: const Size(
                                                AppSizes.touchTarget,
                                                AppSizes.touchTarget,
                                              ),
                                              backgroundColor: mentionMenuOpen
                                                  ? context.palette.brandSoft
                                                  : null,
                                            ),
                                            onPressed: onMention,
                                            icon: Icon(
                                              Icons.alternate_email_rounded,
                                              color: mentionMenuOpen
                                                  ? context.colors.primary
                                                  : context.palette.brandStrong,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Directionality(
                                            textDirection: outerDirection,
                                            child: TextField(
                                              controller: controller,
                                              focusNode: focusNode,
                                              minLines: 1,
                                              maxLines: 5,
                                              maxLength: 2000,
                                              textInputAction:
                                                  TextInputAction.newline,
                                              buildCounter: (
                                                context, {
                                                required currentLength,
                                                required isFocused,
                                                maxLength,
                                              }) => null,
                                              decoration: InputDecoration(
                                                hintText: hintText,
                                                isDense: true,
                                                filled: false,
                                                border: InputBorder.none,
                                                enabledBorder: InputBorder.none,
                                                focusedBorder: InputBorder.none,
                                                disabledBorder:
                                                    InputBorder.none,
                                                errorBorder: InputBorder.none,
                                                focusedErrorBorder:
                                                    InputBorder.none,
                                                contentPadding:
                                                    const EdgeInsets.fromLTRB(
                                                      4,
                                                      12,
                                                      16,
                                                      12,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (showCounter)
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        top: 4,
                                        start: 12,
                                      ),
                                      child: Text(
                                        context.l10n.digits(
                                          '${value.text.length}/2000',
                                        ),
                                        style: context.texts.labelSmall
                                            ?.copyWith(
                                              color: context.palette.textMuted,
                                            ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Padding(
                              padding: EdgeInsets.only(
                                bottom: showCounter ? 20 : 0,
                              ),
                              child: IconButton.filled(
                                tooltip: onCancelEdit == null
                                    ? context.l10n.sendMessage
                                    : context.l10n.saveChanges,
                                style: IconButton.styleFrom(
                                  backgroundColor: Theme.of(context)
                                      .colorScheme
                                      .primary,
                                  foregroundColor: Theme.of(context)
                                      .colorScheme
                                      .onPrimary,
                                  disabledBackgroundColor:
                                      context.palette.brandSoft,
                                  disabledForegroundColor:
                                      context.palette.textSecondary,
                                  minimumSize: const Size(
                                    AppSizes.touchTarget,
                                    AppSizes.touchTarget,
                                  ),
                                  shape: const CircleBorder(),
                                ),
                                onPressed: busy || value.text.trim().isEmpty
                                    ? null
                                    : onSend,
                                icon: busy
                                    ? SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: context.palette.textSecondary,
                                        ),
                                      )
                                    : Icon(
                                        onCancelEdit == null
                                            ? Icons.send_rounded
                                            : Icons.check_rounded,
                                        textDirection: outerDirection,
                                      ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

typedef OutingChatComposer = MessageComposer;
