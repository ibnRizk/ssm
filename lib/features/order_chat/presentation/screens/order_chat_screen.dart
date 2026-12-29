import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/error_text.dart';
import '../../../../core/widgets/simple_app_bar.dart';
import '../cubit/order_chat_cubit.dart';
import '../cubit/order_chat_state.dart';
import '../cubit/order_chat_unread_cubit.dart';
import '../utils/order_chat_labels.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_empty_view.dart';
import '../widgets/chat_message_list.dart';

/// An order's chat with its store. Expects an [OrderChatCubit] and an
/// [OrderChatImagesCubit] above it (provided at the route).
///
/// Stateful for the draft's controller, pausing in the background, and
/// telling the unread badge the chat is on screen.
class OrderChatScreen extends StatefulWidget {
  const OrderChatScreen({super.key});

  @override
  State<OrderChatScreen> createState() => _OrderChatScreenState();
}

class _OrderChatScreenState extends State<OrderChatScreen> {
  late final TextEditingController _draft;
  late final AppLifecycleListener _lifecycle;
  late final OrderChatUnreadCubit _unread;
  late final int _orderId;

  @override
  void initState() {
    super.initState();
    final OrderChatCubit cubit = context.read<OrderChatCubit>();
    _orderId = cubit.orderId;
    _draft = TextEditingController();
    _unread = context.read<OrderChatUnreadCubit>()..opened(_orderId);
    _lifecycle = AppLifecycleListener(
      onHide: cubit.pause,
      onShow: cubit.resume,
    );
  }

  @override
  void dispose() {
    _unread.closed(_orderId);
    _lifecycle.dispose();
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: BlocSelector<OrderChatCubit, OrderChatState, String?>(
          selector: (OrderChatState state) =>
              state is OrderChatLoaded ? state.storeName : null,
          builder: (BuildContext context, String? store) => SimpleAppBar(
            title: store ?? Strings.orderChatTitle,
            onBack: () => context.pop(),
          ),
        ),
      ),
      body: BlocConsumer<OrderChatCubit, OrderChatState>(
        listenWhen: (OrderChatState previous, OrderChatState current) =>
            _noticeOf(current) != null &&
            _noticeOf(previous) != _noticeOf(current),
        listener: (BuildContext context, OrderChatState state) =>
            showAppSnackBar(
              context: context,
              message: _noticeOf(state)!.message,
              type: ToastType.error,
            ),
        builder: (BuildContext context, OrderChatState state) =>
            switch (state) {
              OrderChatLoading() => const Center(
                child: CircularProgressIndicator(),
              ),
              OrderChatError(:final failure) => ErrorText(
                message: failure.userMessage,
                onRetry: () => context.read<OrderChatCubit>().load(),
              ),
              final OrderChatLoaded loaded => Column(
                children: <Widget>[
                  _OrderStrip(orderId: _orderId),
                  Expanded(
                    child: loaded.isEmpty
                        ? ChatEmptyView(
                            canSend: loaded.canSend,
                            onStarter: _startWith,
                          )
                        : ChatMessageList(state: loaded),
                  ),
                  ChatComposer(controller: _draft),
                ],
              ),
            },
      ),
    );
  }

  void _startWith(String starter) => _draft.value = TextEditingValue(
    text: starter,
    selection: TextSelection.collapsed(offset: starter.length),
  );

  static OrderChatNotice? _noticeOf(OrderChatState state) =>
      state is OrderChatLoaded ? state.notice : null;
}

/// Which order this is about, under the store's name.
class _OrderStrip extends StatelessWidget {
  final int orderId;

  const _OrderStrip({required this.orderId});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(bottom: 8.h),
      color: c.surface,
      child: Text(
        Strings.orderChatOrderNumber(orderId),
        textAlign: TextAlign.center,
        style: AppTextStyles.caption(color: c.textSecondary),
      ),
    );
  }
}
