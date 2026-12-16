import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const _viewType = 'acio_lite/liquid_glass_button';

Future<bool> supportsLiquidGlass() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return false;
  try {
    return await const MethodChannel('acio_lite/liquid_glass')
            .invokeMethod<bool>('isAvailable') ??
        false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}

class LiquidGlassButton extends StatefulWidget {
  const LiquidGlassButton({
    super.key,
    required this.label,
    required this.symbol,
    required this.onPressed,
    this.prominent = false,
    this.iconOnly = false,
  });

  final String label;
  final String symbol;
  final VoidCallback? onPressed;
  final bool prominent;
  final bool iconOnly;

  @override
  State<LiquidGlassButton> createState() => _LiquidGlassButtonState();
}

class _LiquidGlassButtonState extends State<LiquidGlassButton> {
  MethodChannel? _channel;

  bool get _enabled => widget.onPressed != null;

  void _onViewCreated(int id) {
    if (!mounted) return;
    final channel = MethodChannel('$_viewType/$id');
    _channel = channel;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'pressed' && mounted) widget.onPressed?.call();
    });
    _updateEnabled();
  }

  Future<void> _updateEnabled() async {
    try {
      await _channel?.invokeMethod<void>('setEnabled', _enabled);
    } on MissingPluginException {
      // The native view may already have been disposed.
    }
  }

  @override
  void didUpdateWidget(covariant LiquidGlassButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.onPressed != null) != _enabled) _updateEnabled();
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.iconOnly ? 48 : null,
      height: 50,
      child: UiKitView(
        viewType: _viewType,
        layoutDirection: Directionality.of(context),
        creationParams: {
          'label': widget.label,
          'symbol': widget.symbol,
          'prominent': widget.prominent,
          'iconOnly': widget.iconOnly,
          'enabled': _enabled,
        },
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: _onViewCreated,
      ),
    );
  }
}
