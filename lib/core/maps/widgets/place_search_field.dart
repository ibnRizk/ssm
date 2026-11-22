import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../utils/values/strings.dart';
import '../map_place.dart';
import '../place_search_cubit.dart';
import '../place_search_state.dart';

/// A search box that floats over a map, with its suggestions beneath it.
/// Expects a [PlaceSearchCubit] above it. While search is unavailable it's
/// just a box that never suggests anything.
///
/// Stateful only to own the text controller and focus node.
class PlaceSearchField extends StatefulWidget {
  const PlaceSearchField({super.key});

  @override
  State<PlaceSearchField> createState() => _PlaceSearchFieldState();
}

class _PlaceSearchFieldState extends State<PlaceSearchField> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _pick(PlaceSuggestion suggestion) {
    _focus.unfocus();
    _controller.text = suggestion.title;
    context.read<PlaceSearchCubit>().select(suggestion);
  }

  void _clear() {
    _controller.clear();
    context.read<PlaceSearchCubit>().clearSuggestions();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final BorderRadius radius = BorderRadius.circular(AppRadius.md.r);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Material(
          color: c.surface,
          elevation: 2,
          borderRadius: radius,
          child: TextField(
            controller: _controller,
            focusNode: _focus,
            textInputAction: TextInputAction.search,
            onChanged: context.read<PlaceSearchCubit>().queryChanged,
            style: AppTextStyles.body(color: c.textPrimary),
            decoration: InputDecoration(
              hintText: Strings.mapSearchHint,
              hintStyle: AppTextStyles.body(color: c.textHint),
              prefixIcon: Icon(Icons.search_rounded, color: c.textSecondary),
              suffixIcon: _TrailingIcon(
                controller: _controller,
                onClear: _clear,
              ),
              border: OutlineInputBorder(
                borderRadius: radius,
                borderSide: BorderSide.none,
              ),
              filled: true,
              fillColor: c.surface,
              contentPadding: EdgeInsets.symmetric(vertical: AppSpacing.sm.h),
            ),
          ),
        ),
        _Suggestions(onPick: _pick),
      ],
    );
  }
}

/// A spinner while searching, a clear button once something is typed.
class _TrailingIcon extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onClear;

  const _TrailingIcon({required this.controller, required this.onClear});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocSelector<PlaceSearchCubit, PlaceSearchState, bool>(
      selector: (PlaceSearchState state) => state.searching,
      builder: (BuildContext context, bool searching) {
        if (searching) {
          return Padding(
            padding: EdgeInsets.all(AppSpacing.sm.r),
            child: SizedBox(
              width: 18.r,
              height: 18.r,
              child: const CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        return ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (_, TextEditingValue value, _) => value.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: Strings.mapSearchClear,
                  onPressed: onClear,
                  icon: Icon(Icons.close_rounded, color: c.textSecondary),
                ),
        );
      },
    );
  }
}

class _Suggestions extends StatelessWidget {
  final ValueChanged<PlaceSuggestion> onPick;

  const _Suggestions({required this.onPick});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocSelector<
      PlaceSearchCubit,
      PlaceSearchState,
      List<PlaceSuggestion>
    >(
      selector: (PlaceSearchState state) => state.suggestions,
      builder: (BuildContext context, List<PlaceSuggestion> suggestions) {
        if (suggestions.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: EdgeInsets.only(top: AppSpacing.xs.h),
          child: Material(
            color: c.surface,
            elevation: 2,
            borderRadius: BorderRadius.circular(AppRadius.md.r),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: 240.h),
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: suggestions.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: c.border),
                itemBuilder: (BuildContext context, int index) {
                  final PlaceSuggestion suggestion = suggestions[index];
                  final String? subtitle = suggestion.subtitle;
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.location_on_outlined,
                      color: c.secondary,
                    ),
                    title: Text(
                      suggestion.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.body(color: c.textPrimary),
                    ),
                    subtitle: subtitle == null
                        ? null
                        : Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption(
                              color: c.textSecondary,
                            ),
                          ),
                    onTap: () => onPick(suggestion),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
