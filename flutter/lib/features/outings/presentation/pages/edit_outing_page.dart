import 'package:flutter/material.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';

/// Opens the 2-step outing wizard starting on Step 1 (Location) in edit mode,
/// keeping the outing name locked.
class EditOutingPage extends StatelessWidget {
  const EditOutingPage({super.key, required this.outing});
  final Outing outing;

  @override
  Widget build(BuildContext context) => CreateOutingPage.edit(outing: outing);
}
