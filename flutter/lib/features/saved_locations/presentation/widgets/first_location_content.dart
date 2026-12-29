import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/saved_location.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/first_location_selection.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/first_location_fields.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/first_location_map.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_name_field.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_design.dart';

/// Modular layout widget composing FirstLocationPage for portrait and landscape.
class FirstLocationContent extends StatelessWidget {
  const FirstLocationContent({
    super.key,
    required this.size,
    required this.onboarding,
    required this.makeDefault,
    this.isEditing = false,
    required this.locked,
    required this.saving,
    this.deleting = false,
    required this.canSave,
    required this.edited,
    required this.type,
    required this.nameController,
    required this.mapController,
    required this.selection,
    required this.onClose,
    required this.onSelectType,
    required this.onNameChanged,
    required this.onClearName,
    required this.onSearch,
    required this.onMapTap,
    required this.onGps,
    required this.onSave,
    this.onDelete,
    this.onSignOut,
  });

  final BoxConstraints size;
  final bool onboarding;
  final bool makeDefault;
  final bool isEditing;
  final bool locked;
  final bool saving;
  final bool deleting;
  final bool canSave;
  final bool edited;
  final SavedLocationType type;
  final TextEditingController nameController;
  final YallaMapController mapController;
  final FirstLocationSelection selection;
  final VoidCallback onClose;
  final ValueChanged<SavedLocationType> onSelectType;
  final ValueChanged<String> onNameChanged;
  final VoidCallback onClearName;
  final VoidCallback onSearch;
  final ValueChanged<LatLng> onMapTap;
  final VoidCallback onGps;
  final VoidCallback onSave;
  final VoidCallback? onDelete;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final wide = size.maxWidth >= 650 && size.maxWidth > size.maxHeight;
    final dense = size.maxHeight < 700;
    final margin = dense ? 10.0 : 14.0;
    final innerWidth = size.maxWidth - 2 * margin;
    final gap = SizedBox(height: dense ? 4 : 10);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(color: p.brandSoftBorder, width: 1.4),
    );
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (!onboarding)
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.isDark
                      ? const Color(0xFF231C3F).withValues(alpha: 0.85)
                      : p.surface,
                  border: Border.all(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.14)
                        : p.border,
                  ),
                ),
                child: BackButton(
                  color: p.textSecondary,
                  onPressed: onClose,
                ),
              ),
            Expanded(
              child: Text(
                onboarding
                    ? l.savedLocationSetUpFirst
                    : isEditing
                    ? l.savedLocationEdit
                    : l.savedLocationAdd,
                textAlign: TextAlign.center,
                style: context.texts.titleLarge?.copyWith(
                  fontSize: dense ? 20 : 23,
                  fontWeight: FontWeight.w800,
                  color: p.brandStrong,
                ),
              ),
            ),
            if (!onboarding) const SizedBox(width: 48),
          ],
        ),
        gap,
        FirstLocationTypes(
          availableWidth: wide ? (innerWidth - 12) / 2 : innerWidth,
          selected: type,
          onSelect: locked ? null : onSelectType,
        ),
        SizedBox(height: dense ? 9 : 16),
        Theme(
          data: Theme.of(context).copyWith(
            inputDecorationTheme: Theme.of(context).inputDecorationTheme
                .copyWith(
                  filled: true,
                  fillColor: p.inputFill,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  border: border,
                  enabledBorder: border,
                  prefixIconColor: p.brandStrong,
                ),
          ),
          child: Column(
            children: [
              SavedLocationNameField(
                controller: nameController,
                busy: locked,
                edited: edited,
                onChanged: onNameChanged,
                onClear: onClearName,
              ),
              gap,
              TextField(
                readOnly: true,
                enabled: !locked,
                onTap: onSearch,
                decoration: InputDecoration(
                  hintText: l.savedLocationSearch,
                  hintStyle: context.texts.bodyMedium?.copyWith(
                    color: p.textSecondary,
                  ),
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final map = SizedBox(
      height: dense ? 100 : 170,
      child: FirstLocationMap(
        controller: mapController,
        selection: selection,
        icon: type.icon,
        enabled: !locked,
        onTap: onMapTap,
        onGps: onGps,
      ),
    );
    final summary = FirstLocationSummary(selection: selection);
    final explanation = Container(
      decoration: BoxDecoration(
        color: p.brandSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: dense ? 5 : 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.star_outline_rounded, size: 22, color: p.brandStrong),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              l.setupAccountDefault,
              style: context.texts.bodyMedium?.copyWith(
                color: p.brandStrong,
                fontSize: 13,
                height: 1.3,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SavedLocationsAction(
          label: onboarding
              ? l.savedLocationSaveAndContinue
              : isEditing
              ? l.saveChanges
              : l.savedLocationSave,
          icon: Icons.check_rounded,
          loading: saving,
          onPressed: canSave ? onSave : null,
        ),
        if (isEditing && onDelete != null)
          TextButton.icon(
            onPressed: locked || deleting ? null : onDelete,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: p.danger,
            ),
            icon: deleting
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: p.danger,
                    ),
                  )
                : const Icon(Icons.delete_outline_rounded, size: 18),
            label: Text(l.savedLocationDelete),
          ),
        if (onboarding)
          TextButton(
            onPressed: locked ? null : onSignOut,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: p.brandStrong,
            ),
            child: Text(
              l.logOut,
              style: const TextStyle(decoration: TextDecoration.underline),
            ),
          ),
      ],
    );

    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        margin,
        dense ? 4 : 12,
        margin,
        0,
      ),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: ListView(children: [fields, gap, actions])),
                const SizedBox(width: 12),
                Expanded(
                  child: _fill([
                    Expanded(child: map),
                    gap,
                    summary,
                    gap,
                    if (onboarding || makeDefault) ...[explanation, gap],
                  ]),
                ),
              ],
            )
          : _fill([
              fields,
              gap,
              Expanded(child: map),
              gap,
              summary,
              gap,
              if (onboarding || makeDefault) ...[explanation, gap],
              actions,
            ]),
    );
  }

  Widget _fill(List<Widget> children) => CustomScrollView(
    slivers: [
      SliverFillRemaining(
        hasScrollBody: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ],
  );
}
