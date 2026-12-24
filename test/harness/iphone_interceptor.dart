import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// The iPhone's PointerInterceptor for tests: the same Stack that
/// pointer_interceptor_ios builds, with a plain box for the native view.
///
/// Without it a test gets the Android wrapper, which hands its child through
/// untouched. On an iPhone (and on the web) the Stack loosens the child's
/// constraints: a child that trusted a tight width or height from its parent
/// lays out smaller there, down to 0 x 0 (the driver app's ride sheet, 24 Dec
/// 2026). The box also takes every touch, so nothing under it gets one.
class IPhonePointerInterceptor extends PointerInterceptorPlatform {
  @override
  Widget buildWidget({required Widget child, bool debug = false, Key? key}) {
    return _SameSizeCheck(
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          const Positioned.fill(
            // The native view is opaque to touches.
            child: MetaData(
              behavior: HitTestBehavior.opaque,
              child: SizedBox.expand(),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Android's wrapper: the child, untouched.
class AndroidPointerInterceptor extends PointerInterceptorPlatform {
  @override
  Widget buildWidget({required Widget child, bool debug = false, Key? key}) =>
      child;
}

/// Every wrapped part that laid out smaller than on Android since the last
/// [IPhoneSizes.clear].
class IPhoneSizes {
  static final List<String> smaller = <String>[];

  static void clear() => smaller.clear();
}

class _SameSizeCheck extends SingleChildRenderObjectWidget {
  const _SameSizeCheck({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSameSizeCheck()..place = _place(context);

  /// The widgets around it, nearest first: they name the place in lib.
  static String _place(BuildContext context) {
    final names = <String>[];
    context.visitAncestorElements((e) {
      final key = e.widget.key;
      if (key is ValueKey<String>) names.add("'${key.value}'");
      if (e is StatefulElement && !'${e.widget.runtimeType}'.startsWith('_')) {
        names.add('${e.widget.runtimeType}');
      }
      return names.length < 6;
    });
    return names.join(' < ');
  }
}

class _RenderSameSizeCheck extends RenderProxyBox {
  String place = '';

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final stack = child! as RenderStack;
    final inner = stack.lastChild!;
    if (constraints.isSatisfiedBy(inner.size)) return;
    // Nothing to see on Android either: a message strip without a message.
    if (constraints.constrain(inner.size).isEmpty) return;
    // The Ride check's pill, on its way in: centred on both.
    if (inner.size.height == 36 && place.contains('RideCheckLayer')) return;
    IPhoneSizes.smaller.add('${inner.size} in $constraints: $place');
  }
}
