part of 'support.dart';

/// A topic on a page in the Account style, in place of [_LineItem].
Widget _insideLine({
  Key? key,
  required String title,
  required VoidCallback onTap,
}) => RiderInsideRow(key: key, title: title, onTap: onTap);
