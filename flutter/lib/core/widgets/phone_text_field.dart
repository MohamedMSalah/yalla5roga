import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/input_formatters.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';
import 'package:yalla_5roga/core/utils/validators.dart';
import 'package:yalla_5roga/core/widgets/custom_textfield.dart';

class PhoneTextField extends StatelessWidget {
  const PhoneTextField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.validator,
    this.validate = true,
    this.onChanged,
    this.allowInternational = false,
    this.callingCode = '+20',
    this.onCallingCodeChanged,
    this.textInputAction,
    this.autovalidateMode,
    this.compact = false,
    this.showCountrySelector = false,
  });

  final TextEditingController controller;
  final String? label;
  final String? hint;
  final String? Function(String?)? validator;
  final bool validate;
  final ValueChanged<String>? onChanged;
  final bool allowInternational;
  final String callingCode;
  final ValueChanged<String>? onCallingCodeChanged;
  final TextInputAction? textInputAction;
  final AutovalidateMode? autovalidateMode;
  final bool compact;
  final bool showCountrySelector;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (allowInternational) {
      return CustomTextField(
        controller: controller,
        onChanged: onChanged,
        label: label ?? l10n.phone,
        hint:
            hint ??
            (onCallingCodeChanged == null
                ? l10n.internationalPhoneHint
                : l10n.nationalPhoneNumberHint),
        keyboardType: TextInputType.phone,
        textDirection: TextDirection.ltr,
        validator: validator,
        prefix: onCallingCodeChanged == null
            ? null
            : Padding(
                padding: EdgeInsetsDirectional.only(start: 12.w, end: 8.w),
                child: _countrySelector(
                  context,
                  codes: _callingCodes,
                  selectedCode: callingCode,
                  onChanged: (value) {
                    if (value != null) onCallingCodeChanged!(value);
                  },
                ),
              ),
      );
    }
    // Phone digits retain LTR ordering when the surrounding controls mirror.
    return CustomTextField(
      controller: controller,
      onChanged: onChanged,
      label: label ?? l10n.phone,
      hint: hint ?? l10n.phoneHint,
      keyboardType: TextInputType.phone,
      textInputAction: textInputAction,
      textDirection: TextDirection.ltr,
      autovalidateMode: autovalidateMode,
      compact: compact,
      mirrorDecoration: showCountrySelector,
      prefix: showCountrySelector
          ? _egyptianPrefix(context)
          : Padding(
              padding: EdgeInsetsDirectional.only(start: 12.w, end: 8.w),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.phone_outlined,
                    size: 18.w,
                    color: AppColors.brand600,
                  ),
                  6.gapW,
                  Text(
                    l10n.phoneCountryCode,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: Responsive.fontBody,
                    ),
                  ),
                ],
              ),
            ),
      inputFormatters: [
        InputFormatters.localizedDigits(
          arabicDisplay: l10n.locale.languageCode == 'ar',
          maxLength: PhoneNumberUtils.egyptMaxInputLength,
        ),
      ],
      validator:
          validator ??
          (validate ? (value) => Validators.phone(value, l10n) : null),
    );
  }

  Widget _egyptianPrefix(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 10, end: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _countrySelector(
            context,
            codes: const ['20'],
            selectedCode: '+20',
            showEgyptFlag: true,
            // The authentication service supports Egyptian numbers.
            onChanged: (_) {},
          ),
          SizedBox(
            width: AppSpacing.md,
            height: 22,
            child: VerticalDivider(width: 1, color: palette.border),
          ),
          Icon(Icons.phone_outlined, size: 18, color: palette.textSecondary),
        ],
      ),
    );
  }

  Widget _countrySelector(
    BuildContext context, {
    required List<String> codes,
    required String selectedCode,
    required ValueChanged<String?> onChanged,
    bool showEgyptFlag = false,
  }) {
    final l10n = context.l10n;
    return Semantics(
      label: l10n.countryCallingCode,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selectedCode,
          isDense: false,
          itemHeight: null,
          menuMaxHeight: MediaQuery.sizeOf(context).height * .5,
          items: [
            for (final code in codes)
              DropdownMenuItem(
                value: '+$code',
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSizes.touchTarget,
                  ),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showEgyptFlag && code == '20') ...[
                          SvgPicture.asset(
                            'assets/branding/egypt_flag.svg',
                            width: 25,
                            height: 17,
                            excludeFromSemantics: true,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                        ],
                        Text(
                          l10n.digits('+$code'),
                          textDirection: TextDirection.ltr,
                          style: showEgyptFlag
                              ? context.texts.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: context.palette.textPrimary,
                                )
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
          onChanged: onChanged,
          icon: Icon(
            showEgyptFlag
                ? Icons.keyboard_arrow_down_rounded
                : Icons.arrow_drop_down,
            size: showEgyptFlag ? 18 : 24,
          ),
        ),
      ),
    );
  }

  // Shared country calling codes; Egypt is the initial selection in group forms.
  static const _callingCodes = [
    '1',
    '7',
    '20',
    '27',
    '30',
    '31',
    '32',
    '33',
    '34',
    '36',
    '39',
    '40',
    '41',
    '43',
    '44',
    '45',
    '46',
    '47',
    '48',
    '49',
    '51',
    '52',
    '53',
    '54',
    '55',
    '56',
    '57',
    '58',
    '60',
    '61',
    '62',
    '63',
    '64',
    '65',
    '66',
    '81',
    '82',
    '84',
    '86',
    '90',
    '91',
    '92',
    '93',
    '94',
    '95',
    '98',
    '211',
    '212',
    '213',
    '216',
    '218',
    '220',
    '221',
    '222',
    '223',
    '224',
    '225',
    '226',
    '227',
    '228',
    '229',
    '230',
    '231',
    '232',
    '233',
    '234',
    '235',
    '236',
    '237',
    '238',
    '239',
    '240',
    '241',
    '242',
    '243',
    '244',
    '245',
    '246',
    '247',
    '248',
    '249',
    '250',
    '251',
    '252',
    '253',
    '254',
    '255',
    '256',
    '257',
    '258',
    '260',
    '261',
    '262',
    '263',
    '264',
    '265',
    '266',
    '267',
    '268',
    '269',
    '290',
    '291',
    '297',
    '298',
    '299',
    '350',
    '351',
    '352',
    '353',
    '354',
    '355',
    '356',
    '357',
    '358',
    '359',
    '370',
    '371',
    '372',
    '373',
    '374',
    '375',
    '376',
    '377',
    '378',
    '380',
    '381',
    '382',
    '383',
    '385',
    '386',
    '387',
    '389',
    '420',
    '421',
    '423',
    '500',
    '501',
    '502',
    '503',
    '504',
    '505',
    '506',
    '507',
    '508',
    '509',
    '590',
    '591',
    '592',
    '593',
    '594',
    '595',
    '596',
    '597',
    '598',
    '599',
    '670',
    '672',
    '673',
    '674',
    '675',
    '676',
    '677',
    '678',
    '679',
    '680',
    '681',
    '682',
    '683',
    '685',
    '686',
    '687',
    '688',
    '689',
    '690',
    '691',
    '692',
    '850',
    '852',
    '853',
    '855',
    '856',
    '880',
    '886',
    '960',
    '961',
    '962',
    '963',
    '964',
    '965',
    '966',
    '967',
    '968',
    '970',
    '971',
    '972',
    '973',
    '974',
    '975',
    '976',
    '977',
    '992',
    '993',
    '994',
    '995',
    '996',
    '998',
  ];
}
