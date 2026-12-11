import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';

class SavedLocationNameField extends StatelessWidget {
  const SavedLocationNameField({
    super.key,
    required this.controller,
    required this.busy,
    required this.edited,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool busy;
  final bool edited;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return TextField(
      controller: controller,
      enabled: !busy,
      maxLength: 100,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: l.savedLocationName,
        hintText: l.savedLocationNameHint,
        prefixIcon: const Icon(Icons.edit_outlined),
        counterText: '',
        errorText: edited && controller.text.trim().isEmpty
            ? l.savedLocationNameRequired
            : null,
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                onPressed: busy ? null : onClear,
                icon: const Icon(Icons.close_rounded),
              ),
      ),
    );
  }
}
