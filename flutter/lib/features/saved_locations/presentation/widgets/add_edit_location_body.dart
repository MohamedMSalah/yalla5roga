import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/maps/location_repository.dart';
import 'package:yalla_5roga/core/maps/location_search_provider.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/saved_location.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_address_picker.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_default_option.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_editor_actions.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_gps_feedback.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_name_field.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_privacy_options.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_selected_address.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_design.dart';

/// Modular form body widget for AddEditLocationPage.
class AddEditLocationBody extends StatelessWidget {
  const AddEditLocationBody({
    super.key,
    required this.readFailure,
    required this.writeFailure,
    required this.type,
    required this.busy,
    required this.choosing,
    required this.submitting,
    required this.canSave,
    required this.saveAttempted,
    required this.nameEdited,
    required this.nameController,
    required this.search,
    required this.mapKey,
    required this.mapController,
    required this.initialCenter,
    required this.point,
    required this.query,
    required this.resolvingAddress,
    required this.address,
    required this.locationIssue,
    required this.currentDefault,
    required this.setAsDefault,
    required this.privacy,
    required this.groups,
    required this.exactGroups,
    required this.onSelectType,
    required this.onNameChanged,
    required this.onClearName,
    required this.onPointSelected,
    required this.onGps,
    required this.onClearSearch,
    required this.onSearchHit,
    required this.onDefaultChanged,
    required this.onPrivacyChanged,
    required this.onGroupChanged,
    required this.onSave,
    required this.onDelete,
  });

  final Failure? readFailure;
  final Failure? writeFailure;
  final SavedLocationType? type;
  final bool busy;
  final bool choosing;
  final bool submitting;
  final bool canSave;
  final bool saveAttempted;
  final bool nameEdited;
  final TextEditingController nameController;
  final LocationSearchProvider search;
  final GlobalKey mapKey;
  final YallaMapController mapController;
  final LatLng initialCenter;
  final LatLng? point;
  final TextEditingController query;
  final bool resolvingAddress;
  final String? address;
  final MapLocationIssue? locationIssue;
  final bool currentDefault;
  final bool setAsDefault;
  final SavedLocationPrivacy privacy;
  final GroupsProvider? groups;
  final Set<String> exactGroups;
  final ValueChanged<SavedLocationType> onSelectType;
  final ValueChanged<String> onNameChanged;
  final VoidCallback onClearName;
  final ValueChanged<LatLng> onPointSelected;
  final VoidCallback onGps;
  final VoidCallback onClearSearch;
  final ValueChanged<LocationHit> onSearchHit;
  final ValueChanged<bool> onDefaultChanged;
  final ValueChanged<SavedLocationPrivacy> onPrivacyChanged;
  final void Function(String id, bool selected) onGroupChanged;
  final VoidCallback onSave;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: Responsive.pagePadding(),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (readFailure is NetworkFailure)
                  const AppOfflineIndicator(isOffline: true),
                Text(
                  l.savedLocationQuickTypes,
                  style: context.texts.titleMedium,
                ),
                const SizedBox(height: 8),
                SavedLocationTypeGrid(
                  selected: type,
                  onSelect: busy ? null : onSelectType,
                ),
                const SizedBox(height: 16),
                SavedLocationNameField(
                  controller: nameController,
                  busy: busy,
                  edited: nameEdited,
                  onChanged: onNameChanged,
                  onClear: onClearName,
                ),
                const SizedBox(height: 12),
                SavedLocationAddressPicker(
                  busy: busy,
                  search: search,
                  mapKey: mapKey,
                  mapController: mapController,
                  initialCenter: initialCenter,
                  point: point,
                  pinIcon: type?.icon ?? Icons.place_rounded,
                  query: query,
                  onSelected: onPointSelected,
                  onMapMoved: () {},
                  onGps: onGps,
                  onClear: onClearSearch,
                  onHit: onSearchHit,
                ),
                const SizedBox(height: 10),
                SavedLocationSelectedAddress(
                  hasPoint: point != null,
                  resolving: resolvingAddress,
                  address: address,
                ),
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  onPressed: busy ? null : onGps,
                  icon: const Icon(Icons.my_location_rounded),
                  label: Text(l.savedLocationUseGps),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                ),
                if (choosing) const LinearProgressIndicator(),
                if (locationIssue case final issue?)
                  SavedLocationGpsFeedback(issue: issue),
                const SizedBox(height: 14),
                SavedLocationDefaultOption(
                  first: false,
                  currentDefault: currentDefault,
                  selected: setAsDefault,
                  onChanged: busy ? null : onDefaultChanged,
                ),
                const SizedBox(height: 12),
                SavedLocationsSurface(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                    leading: const SavedLocationGlyph(Icons.tune_rounded),
                    title: Text(l.savedLocationAdvanced),
                    childrenPadding: const EdgeInsetsDirectional.fromSTEB(
                      12,
                      0,
                      12,
                      12,
                    ),
                    children: [
                      SavedLocationPrivacyOptions(
                        busy: busy,
                        groups: groups,
                        privacy: privacy,
                        exactGroups: exactGroups,
                        onPrivacyChanged: onPrivacyChanged,
                        onGroupChanged: onGroupChanged,
                      ),
                    ],
                  ),
                ),
                SavedLocationEditorActions(
                  failure: writeFailure,
                  showFailure: saveAttempted,
                  isEditing: true,
                  saving: submitting,
                  onSave: canSave ? onSave : null,
                  onDelete: busy ? null : onDelete,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
