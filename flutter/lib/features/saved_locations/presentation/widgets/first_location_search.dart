import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/maps/location_repository.dart';
import 'package:yalla_5roga/core/maps/location_search_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';
import 'package:yalla_5roga/core/widgets/app_search_field.dart';

class FirstLocationSearch extends StatefulWidget {
  const FirstLocationSearch({super.key});

  static Future<LocationHit?> show(BuildContext context) {
    final repo = context.read<LocationRepository>();
    final language = context.l10n.locale.languageCode;
    return AppBottomSheet.show<LocationHit>(
      context: context,
      builder: (_) => ChangeNotifierProvider(
        create: (_) => LocationSearchProvider(repo, language: language),
        child: const FirstLocationSearch(),
      ),
    );
  }

  @override
  State<FirstLocationSearch> createState() => _FirstLocationSearchState();
}

class _FirstLocationSearchState extends State<FirstLocationSearch> {
  final _query = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final search = context.watch<LocationSearchProvider>();
    final l = context.l10n;
    final height =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: AppSearchField(
                controller: _query,
                focusNode: _focus,
                hint: l.savedLocationSearch,
                onChanged: search.search,
                onSubmitted: search.search,
                onClear: _query.text.isEmpty
                    ? null
                    : () {
                        _query.clear();
                        search.search('');
                      },
              ),
            ),
            const CloseButton(),
          ],
        ),
        if (search.busy)
          const LinearProgressIndicator()
        else if (_query.text.trim().length >= 2)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: (height - 140).clamp(96, 340).toDouble(),
            ),
            child: ListView(
              shrinkWrap: true,
              children: [
                if (search.failed || search.hits.isEmpty)
                  ListTile(
                    title: Text(
                      search.failed
                          ? l.savedLocationSearchUnavailable
                          : l.noPlaceResults,
                    ),
                    trailing: search.failed
                        ? IconButton(
                            tooltip: l.retry,
                            icon: const Icon(Icons.refresh),
                            onPressed: () => search.search(_query.text),
                          )
                        : null,
                  ),
                for (final hit in search.hits)
                  ListTile(
                    leading: Icon(
                      hit.landmark
                          ? Icons.account_balance
                          : hit.regionBounds != null
                          ? Icons.map_outlined
                          : Icons.place_outlined,
                    ),
                    title: Text(hit.name),
                    subtitle: Text(
                      {
                        hit.address ?? hit.area,
                        ?hit.governorate,
                      }.where((s) => s.isNotEmpty).join(', '),
                    ),
                    onTap: () => Navigator.pop(context, hit),
                  ),
                if (search.attribution case final credit?)
                  Text(credit, style: context.texts.labelSmall),
              ],
            ),
          ),
      ],
    );
  }
}
