import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/create_outing_provider.dart';

class CreationScheduleSheet extends StatelessWidget {
  const CreationScheduleSheet({
    super.key,
    required this.form,
    required this.isCurrent,
    required this.onDate,
    required this.onTime,
  });

  final CreateOutingProvider form;
  final bool Function() isCurrent;
  final VoidCallback onDate;
  final VoidCallback onTime;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: form,
    builder: (context, _) => !isCurrent()
        ? const SizedBox.shrink()
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.calendar_today_outlined),
                title: Text(context.l10n.date),
                subtitle: Text(context.l10n.formatCreationDate(form.date)),
                trailing: Icon(context.chevronForward),
                onTap: onDate,
              ),
              ListTile(
                leading: const Icon(Icons.schedule_rounded),
                title: Text(context.l10n.time),
                subtitle: Text(form.formattedTime),
                trailing: Icon(context.chevronForward),
                onTap: onTime,
              ),
            ],
          ),
  );
}
