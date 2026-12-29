import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';
import 'package:yalla_5roga/core/widgets/app_pressable.dart';
import 'package:yalla_5roga/core/widgets/cairo_skyline_header.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/notification_button.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/home_style.dart';
import 'package:yalla_5roga/features/setting/presentation/pages/edit_profile_page.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = HomeStyle(context);
    final (name, photo) = context.select(
      (AuthProvider p) => (p.user?.name, p.user?.imageUrl),
    );

    return CairoSkylineHeader(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(17, 4, 17, 49),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Scale the photo independently of its accessible touch target.
            final avatarSize =
                (constraints.maxWidth * .24).clamp(42.0, 67.2).toDouble() * .65;
            final avatarTargetSize = avatarSize < 48 ? 48.0 : avatarSize;

            return Row(
              children: [
                Tooltip(
                  message: l10n.editProfile,
                  child: Semantics(
                    label: l10n.editProfile,
                    child: AppPressable(
                      onTap: name == null
                          ? null
                          : () => Get.to(() => const EditProfilePage()),
                      child: SizedBox.square(
                        dimension: avatarTargetSize,
                        child: Center(
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: AppPalette.sunsetGradient,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(2.2),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: style.avatar,
                                ),
                                child: AppNetworkImage(
                                  url: photo ?? '',
                                  width: avatarSize,
                                  height: avatarSize,
                                  radius: avatarSize / 2,
                                  placeholder: Icon(
                                    Icons.person_rounded,
                                    color: style.accent,
                                    size: avatarSize / 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.greetingForHour(DateTime.now().hour),
                        style: context.texts.bodySmall?.copyWith(
                          fontSize: HomeStyle.greeting,
                          color: style.muted,
                        ),
                      ),
                      Text(
                        name?.trim().split(RegExp(r'\s+')).first ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.headlineLarge?.copyWith(
                          fontSize: HomeStyle.userName,
                          fontWeight: FontWeight.w800,
                          height: 1.18,
                          color: style.text,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const NotificationButton(showUnreadDot: true),
              ],
            );
          },
        ),
      ),
    );
  }
}
