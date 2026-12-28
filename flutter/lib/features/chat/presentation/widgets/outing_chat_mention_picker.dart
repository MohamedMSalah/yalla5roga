import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/core/widgets/user_avatar.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';

class MentionSuggestions extends StatefulWidget {
  const MentionSuggestions({
    super.key,
    required this.members,
    required this.onSelected,
    required this.title,
    required this.emptyLabel,
    this.onClose,
    this.isLoading = false,
    this.loadingLabel,
    this.errorMessage,
    this.onRetry,
    this.showSearch = false,
    this.searchHint,
    this.searchQuery = '',
    this.onSearchChanged,
    this.maxHeight = 260,
    this.showMentionAll = false,
    this.mentionAllLabel = '',
    this.mentionAllSubtitle = '',
    this.onMentionAll,
  });

  final List<GroupMember> members;
  final ValueChanged<GroupMember> onSelected;
  final String title;
  final String emptyLabel;
  final VoidCallback? onClose;
  final bool isLoading;
  final String? loadingLabel;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final bool showSearch;
  final String? searchHint;
  final String searchQuery;
  final ValueChanged<String>? onSearchChanged;
  final double maxHeight;
  final bool showMentionAll;
  final String mentionAllLabel;
  final String mentionAllSubtitle;
  final VoidCallback? onMentionAll;

  @override
  State<MentionSuggestions> createState() => _MentionSuggestionsState();
}

class _MentionSuggestionsState extends State<MentionSuggestions> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.searchQuery);
  }

  @override
  void didUpdateWidget(covariant MentionSuggestions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != _searchController.text) {
      _searchController.value = TextEditingValue(
        text: widget.searchQuery,
        selection: TextSelection.collapsed(offset: widget.searchQuery.length),
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final showAllRow = widget.showMentionAll && widget.onMentionAll != null;
    final itemCount = widget.members.length + (showAllRow ? 1 : 0);

    return Semantics(
      container: true,
      label: widget.title,
      child: Container(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(color: palette.border),
          boxShadow: AppShadows.floating(palette.shadow),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.card),
          child: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: widget.maxHeight),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      AppSpacing.md,
                      widget.onClose == null
                          ? AppSpacing.compact
                          : AppSpacing.xs,
                      widget.onClose == null ? AppSpacing.md : AppSpacing.xs,
                      widget.onClose == null ? AppSpacing.sm : 0,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.title,
                            style: context.texts.labelLarge?.copyWith(
                              color: palette.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (widget.onClose != null)
                          IconButton(
                            key: const ValueKey('mention_menu_close'),
                            tooltip: l10n.mentionCloseMenu,
                            style: IconButton.styleFrom(
                              minimumSize: const Size(
                                AppSizes.touchTarget,
                                AppSizes.touchTarget,
                              ),
                            ),
                            onPressed: widget.onClose,
                            icon: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: palette.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (widget.showSearch &&
                      !widget.isLoading &&
                      widget.errorMessage == null)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        AppSpacing.compact,
                        AppSpacing.xs,
                        AppSpacing.compact,
                        AppSpacing.sm,
                      ),
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _searchController,
                        builder: (context, value, _) => TextField(
                          key: const ValueKey('mention_search_field'),
                          controller: _searchController,
                          onChanged: widget.onSearchChanged,
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText:
                                widget.searchHint ?? l10n.mentionSearchHint,
                            isDense: true,
                            filled: true,
                            fillColor: palette.background,
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 20,
                              color: palette.textMuted,
                            ),
                            suffixIcon: value.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: MaterialLocalizations.of(context)
                                        .deleteButtonTooltip,
                                    onPressed: () {
                                      _searchController.clear();
                                      widget.onSearchChanged?.call('');
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                  ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.compact,
                              vertical: AppSpacing.sm,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                              borderSide: BorderSide(color: palette.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                              borderSide: BorderSide(color: palette.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                              borderSide: BorderSide(
                                color: context.colors.primary,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (widget.isLoading && widget.members.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.lg,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator.adaptive(
                              strokeWidth: 2,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.compact),
                          Flexible(
                            child: Text(
                              widget.loadingLabel ??
                                  l10n.mentionLoadingParticipants,
                              style: context.texts.bodyMedium?.copyWith(
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (widget.errorMessage != null &&
                      widget.members.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.compact,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 18,
                                color: context.colors.error,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Flexible(
                                child: Text(
                                  widget.errorMessage!,
                                  style: context.texts.bodyMedium?.copyWith(
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (widget.onRetry != null) ...[
                            const SizedBox(height: AppSpacing.xs),
                            TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(
                                  AppSizes.touchTarget,
                                  AppSizes.touchTarget,
                                ),
                              ),
                              onPressed: widget.onRetry,
                              child: Text(l10n.retry),
                            ),
                          ],
                        ],
                      ),
                    )
                  else if (itemCount == 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.lg,
                      ),
                      child: Text(
                        widget.emptyLabel,
                        textAlign: TextAlign.center,
                        style: context.texts.bodyMedium?.copyWith(
                          color: palette.textMuted,
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        itemCount: itemCount,
                        separatorBuilder: (_, _) =>
                            Divider(height: 1, color: palette.border),
                        itemBuilder: (context, index) {
                          if (showAllRow && index == 0) {
                            return Semantics(
                              button: true,
                              label: widget.mentionAllLabel,
                              child: InkWell(
                                onTap: widget.onMentionAll,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: AppSizes.touchTarget,
                                  ),
                                  child: Padding(
                                    padding:
                                        const EdgeInsetsDirectional.symmetric(
                                          horizontal: AppSpacing.compact,
                                          vertical: AppSpacing.sm,
                                        ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 18,
                                          backgroundColor: palette.brandSoft,
                                          child: Icon(
                                            Icons.groups_outlined,
                                            color: palette.brandStrong,
                                            size: 18,
                                          ),
                                        ),
                                        const SizedBox(
                                          width: AppSpacing.compact,
                                        ),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                widget.mentionAllLabel,
                                                style: context.texts.bodyMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color:
                                                          palette.brandStrong,
                                                    ),
                                              ),
                                              Text(
                                                widget.mentionAllSubtitle,
                                                style: context.texts.labelSmall
                                                    ?.copyWith(
                                                      color: palette.textMuted,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }
                          final member =
                              widget.members[index - (showAllRow ? 1 : 0)];
                          final name = MemberDisplayName.resolve(member);
                          return Semantics(
                            button: true,
                            label: '@$name',
                            child: InkWell(
                              key: ValueKey('mention_option_${member.id}'),
                              onTap: () => widget.onSelected(member),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: AppSizes.touchTarget,
                                ),
                                child: Padding(
                                  padding:
                                      const EdgeInsetsDirectional.symmetric(
                                        horizontal: AppSpacing.compact,
                                        vertical: AppSpacing.sm,
                                      ),
                                  child: Row(
                                    children: [
                                      UserAvatar(
                                        url: member.avatar,
                                        size: 36,
                                        enabled: false,
                                      ),
                                      const SizedBox(width: AppSpacing.compact),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: context.texts.bodyMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                    color: palette.textPrimary,
                                                  ),
                                            ),
                                            Text(
                                              '@$name',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: context.texts.labelSmall
                                                  ?.copyWith(
                                                    color: palette.brandStrong,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

typedef OutingChatMentionPicker = MentionSuggestions;
