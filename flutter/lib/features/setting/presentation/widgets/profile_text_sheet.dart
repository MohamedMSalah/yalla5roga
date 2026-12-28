import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/input_formatters.dart';
import 'package:yalla_5roga/core/utils/validators.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/custom_textfield.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/profile_edit_sheet.dart';

class ProfileTextSheet extends StatefulWidget {
  const ProfileTextSheet.name(this.initialName, {super.key});
  final String initialName;

  @override
  State<ProfileTextSheet> createState() => _ProfileTextSheetState();
}

class _ProfileTextSheetState extends State<ProfileTextSheet> {
  final _form = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final label = l10n.name;
    return ProfileEditSheet(
      title: label,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CustomTextField(
              controller: _controller,
              label: label,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                InputFormatters.maxLength(AppConstants.maxNameLength),
              ],
              validator: (value) => Validators.name(value, l10n),
            ),
            Responsive.spaceMd.gapH,
            CustomButton(label: l10n.saveChanges, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
