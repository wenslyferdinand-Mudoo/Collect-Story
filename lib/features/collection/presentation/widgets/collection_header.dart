import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import 'collection_bottom_sheets.dart';
import 'collection_shared.dart';

class CollectionHeader extends ConsumerWidget {
  const CollectionHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 10,
        20,
        0,
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Ma Collection',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
                height: 1.0,
              ),
            ),
          ),
          HeaderAction(
            icon: Icons.search,
            onTap: () => context.push(AppConstants.routeSearch),
          ),
          const SizedBox(width: 10),
          HeaderAction(
            icon: Icons.filter_alt_outlined,
            onTap: () => FilterBottomSheet.show(context, ref),
          ),
          const SizedBox(width: 10),
          HeaderAction(
            icon: Icons.more_vert,
            onTap: () => OptionsBottomSheet.show(context, ref),
          ),
        ],
      ),
    );
  }
}
