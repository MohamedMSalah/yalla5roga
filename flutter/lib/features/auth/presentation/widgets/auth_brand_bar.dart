import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_icon_button.dart';

class AuthBrandBar extends StatelessWidget {
  const AuthBrandBar({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        if (ModalRoute.of(context)?.canPop ?? false)
          AppIconButton(
            icon: context.chevronBack,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onTap: Get.back,
          )
        else
          SizedBox(width: 48.w.clamp(48.0, double.infinity)),
        const Spacer(),
        Icon(
          Icons.auto_awesome,
          color: context.palette.brandStrong,
          size: 16.w,
        ),
        6.gapW,
        Flexible(
          child: Text(
            l10n.appName,
            style: TextStyle(
              color: context.palette.brandStrong,
              fontWeight: FontWeight.w800,
              fontSize: Responsive.fontBody,
            ),
          ),
        ),
        const Spacer(),
        SizedBox(width: 48.w.clamp(48.0, double.infinity)),
      ],
    );
  }
}
