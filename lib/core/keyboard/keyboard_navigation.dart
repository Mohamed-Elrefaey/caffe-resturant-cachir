import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// App-wide keyboard behaviour:
/// * Backspace (while not typing in a text field) goes back: closes the top
///   dialog or returns to the previous page.
/// * Enter in a single-line text field confirms: inside a dialog it presses
///   the dialog's main button; on a page it presses the page's save/add
///   button — unless the field has its own Enter action (e.g. search).
///   Multi-line fields keep Enter for new lines.
/// A screen with its own nested navigator (the service workspace) registers
/// it here so Backspace goes back inside it first.
abstract final class InnerNavigator {
  static NavigatorState? Function()? current;
}

class KeyboardNavigation extends StatefulWidget {
  const KeyboardNavigation({
    super.key,
    required this.navigator,
    required this.child,
  });

  final NavigatorState? Function() navigator;
  final Widget child;

  @override
  State<KeyboardNavigation> createState() => _KeyboardNavigationState();
}

class _KeyboardNavigationState extends State<KeyboardNavigation> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final key = event.logicalKey;
    final isBack = key == LogicalKeyboardKey.backspace;
    final isEnter =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    if (!isBack && !isEnter) return false;
    final kb = HardwareKeyboard.instance;
    if (kb.isShiftPressed || kb.isControlPressed || kb.isAltPressed) {
      return false;
    }

    final focusContext = FocusManager.instance.primaryFocus?.context;
    final editable = focusContext == null ? null : _editableOf(focusContext);

    if (isBack) {
      if (editable != null) return false; // deleting text
      // Prefer the innermost navigator (e.g. a section inside the service
      // workspace) so Backspace goes back one step there first.
      final inner =
          (focusContext == null ? null : Navigator.maybeOf(focusContext)) ??
          InnerNavigator.current?.call();
      if (inner != null && inner.canPop()) {
        inner.maybePop();
        return true;
      }
      final nav = widget.navigator();
      if (nav == null || !nav.canPop()) return false;
      nav.maybePop();
      return true;
    }

    // Enter
    if (editable == null || focusContext == null) {
      return false; // buttons handle Enter
    }
    if (editable.maxLines != 1) return false; // new line in multi-line fields
    if (editable.onSubmitted != null) return false; // field has its own action
    final action = confirmActionFor(focusContext);
    if (action == null) return false;
    action();
    return true;
  }

  EditableText? _editableOf(BuildContext context) =>
      context.widget is EditableText
      ? context.widget as EditableText
      : context.findAncestorWidgetOfExactType<EditableText>();

  @override
  Widget build(BuildContext context) => widget.child;
}

const _pageConfirmWords = [
  'حفظ',
  'إضافة',
  'اضافة',
  'دخول',
  'تأكيد',
  'Save',
  'Add',
];

/// The button Enter should press for a field at [context]:
/// the last enabled filled button of the enclosing dialog, or on a page an
/// enabled filled button whose label is a save/add/confirm word.
VoidCallback? confirmActionFor(BuildContext context) {
  Element? dialog;
  Element? scaffold;
  context.visitAncestorElements((e) {
    final w = e.widget;
    if (w is AlertDialog || w is Dialog || w is SimpleDialog) {
      dialog = e;
      return false;
    }
    if (w is Scaffold) {
      scaffold = e;
      return false;
    }
    return true;
  });

  final buttons = <Element>[];
  void collect(Element e) {
    final w = e.widget;
    if ((w is ElevatedButton || w is FilledButton) &&
        (w as ButtonStyleButton).onPressed != null) {
      buttons.add(e);
    }
    e.visitChildElements(collect);
  }

  VoidCallback? pressOf(Element e) => (e.widget as ButtonStyleButton).onPressed;

  if (dialog != null) {
    dialog!.visitChildElements(collect);
    return buttons.isEmpty ? null : pressOf(buttons.last);
  }
  if (scaffold != null) {
    scaffold!.visitChildElements(collect);
    for (final b in buttons) {
      final label = _labelOf(b);
      if (_pageConfirmWords.any(label.contains)) return pressOf(b);
    }
  }
  return null;
}

/// Visible text inside a rendered button (works for `.icon` buttons too).
String _labelOf(Element button) {
  final parts = <String>[];
  void walk(Element e) {
    final w = e.widget;
    if (w is Text) parts.add(w.data ?? w.textSpan?.toPlainText() ?? '');
    e.visitChildElements(walk);
  }

  button.visitChildElements(walk);
  return parts.join(' ');
}
