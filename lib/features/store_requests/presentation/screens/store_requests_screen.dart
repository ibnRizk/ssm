import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/error_text.dart';
import '../../../../core/widgets/load_more_footer.dart';
import '../../../../core/widgets/no_data_found.dart';
import '../../../../core/widgets/simple_app_bar.dart';
import '../../domain/entities/store_request_details.dart';
import '../cubit/store_requests_list_cubit.dart';
import '../cubit/store_requests_list_state.dart';
import '../widgets/store_request_card.dart';

/// "My requests" — the customer's store requests, newest first, with
/// pull-to-refresh and paging. A row opens its details; back from there
/// re-reads that row. [StoreRequestsListCubit] is provided by the route.
class StoreRequestsScreen extends StatelessWidget {
  const StoreRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: SimpleAppBar(
        title: Strings.storeRequestsTitle,
        onBack: () => context.pop(),
      ),
      body: const SafeArea(child: _RequestList()),
    );
  }
}

class _RequestList extends StatelessWidget {
  const _RequestList();

  static Future<void> _open(BuildContext context, int requestId) async {
    final StoreRequestsListCubit cubit = context.read<StoreRequestsListCubit>();
    await context.push(AppRoutes.storeRequestPath(requestId));
    // It may have been answered or moved on while open.
    if (!cubit.isClosed) await cubit.refreshRequest(requestId);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<StoreRequestsListCubit, StoreRequestsListState>(
      builder: (BuildContext context, StoreRequestsListState state) =>
          switch (state) {
            StoreRequestsListLoading() => const Center(
              child: CircularProgressIndicator(),
            ),
            StoreRequestsListError(:final failure) => ErrorText(
              message: failure.userMessage,
              onRetry: () => context.read<StoreRequestsListCubit>().load(),
            ),
            StoreRequestsListLoaded(:final requests, :final loadMore) =>
              RefreshIndicator(
                onRefresh: context.read<StoreRequestsListCubit>().load,
                child: NotificationListener<ScrollNotification>(
                  // Fetch the next page a little before the end.
                  onNotification: (ScrollNotification n) {
                    if (n.metrics.axis == Axis.vertical &&
                        n.metrics.extentAfter < 300) {
                      context.read<StoreRequestsListCubit>().loadMoreOnScroll();
                    }
                    return false;
                  },
                  child: ListView.separated(
                    // Pull-to-refresh must work even on a short list.
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.screen.w,
                      AppSpacing.md.h,
                      AppSpacing.screen.w,
                      AppSpacing.xxl.h,
                    ),
                    itemCount: requests.isEmpty ? 1 : requests.length + 1,
                    separatorBuilder: (_, _) =>
                        SizedBox(height: AppSpacing.sm.h),
                    itemBuilder: (BuildContext context, int index) {
                      if (requests.isEmpty) {
                        return Padding(
                          padding: EdgeInsets.only(top: AppSpacing.xxl.h),
                          child: NoDataFound(text: Strings.storeRequestsEmpty),
                        );
                      }
                      if (index == requests.length) {
                        return LoadMoreFooter(
                          status: loadMore,
                          onRetry: context
                              .read<StoreRequestsListCubit>()
                              .loadMore,
                        );
                      }
                      final StoreRequestDetails request = requests[index];
                      return StoreRequestCard(
                        key: ValueKey<int>(request.id),
                        request: request,
                        onTap: () => _open(context, request.id),
                      );
                    },
                  ),
                ),
              ),
          },
    );
  }
}
