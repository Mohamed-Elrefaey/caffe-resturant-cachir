import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

enum ToastKind { info, success, warning, error }

const toastOpacity = 0.82;

OverlayEntry? _current;

/// Semi-transparent notification at the far right edge (vertically centred)
/// that slides in from the side and slides back out the same way.
void showToast(
  BuildContext context,
  String message, {
  ToastKind kind = ToastKind.info,
  Duration duration = const Duration(seconds: 3),
  OverlayState? overlayState,
}) {
  final overlay = overlayState ?? Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _current?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Toast(
      message: message,
      kind: kind,
      duration: duration,
      onDone: () {
        if (_current == entry) _current = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _current = entry;
  overlay.insert(entry);
}

class _Toast extends StatefulWidget {
  const _Toast({
    required this.message,
    required this.kind,
    required this.duration,
    required this.onDone,
  });

  final String message;
  final ToastKind kind;
  final Duration duration;
  final VoidCallback onDone;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _anim.forward();
    _timer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (!mounted) return;
    await _anim.reverse();
    widget.onDone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  Color get _color => switch (widget.kind) {
    ToastKind.info => const Color(0xFF2A2F45),
    ToastKind.success => const Color(0xFF1E6B45),
    ToastKind.warning => const Color(0xFFB25A00),
    ToastKind.error => const Color(0xFFB3261E),
  };

  @override
  Widget build(BuildContext context) {
    final width = math.min(420.0, MediaQuery.sizeOf(context).width - 32);
    return Positioned(
      right: 16,
      top: 0,
      bottom: 0,
      child: Center(
        child: SlideTransition(
          // Slides in from beyond the right edge and back out the same way.
          position: Tween(
            begin: const Offset(1.2, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic)),
          child: FadeTransition(
            opacity: _anim,
            child: Material(
              key: const ValueKey('toast'),
              color: _color.withValues(alpha: toastOpacity),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _dismiss,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width, minWidth: 220),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    child: Text(
                      widget.message,
                      style: const TextStyle(color: Colors.white, fontSize: 15),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
