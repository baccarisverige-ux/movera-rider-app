part of 'route_picker_page.dart';

/// The suggestion list rows.
extension _RoutePickerRows on _RoutePickerPageState {
  Widget _highlighted(String text, {FontWeight base = FontWeight.w500}) {
    final range = matchRange(text, _query);
    if (range == null) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _t(16, weight: base),
      );
    }
    final (start, end) = range;
    return Text.rich(
      TextSpan(
        style: _t(16, weight: base),
        children: [
          TextSpan(text: text.substring(0, start)),
          TextSpan(
            text: text.substring(start, end),
            style: _t(
              16,
              weight: FontWeight.w700,
              color: _RoutePickerPageState._accent,
            ),
          ),
          TextSpan(text: text.substring(end)),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _row({
    Key? key,
    IconData? icon,
    Widget? leading,
    required Widget title,
    String subtitle = '',
    String? trailing,
    Color iconColor = _RoutePickerPageState._muted,
    VoidCallback? onTap,
    bool last = false,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 70),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: last
              ? null
              : const Border(
                  bottom: BorderSide(color: _RoutePickerPageState._line),
                ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: leading ?? Icon(icon, color: iconColor, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  title,
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _t(
                        14,
                        weight: FontWeight.w400,
                        color: _RoutePickerPageState._muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              Text(
                trailing,
                style: _t(
                  14,
                  weight: FontWeight.w400,
                  color: _RoutePickerPageState._muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
