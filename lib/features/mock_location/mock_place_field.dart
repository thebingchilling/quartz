import 'dart:async';
import 'dart:math';

import 'package:fl_clash/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mock_location/mock_location.dart';

import 'mock_location_link.dart';
import 'mock_location_provider.dart';
import 'mock_location_strings.dart';

/// The box for a Google Maps link or coordinates, with paste and clear.
class MockPlaceField extends ConsumerStatefulWidget {
  const MockPlaceField({required this.focusNode, super.key});

  final FocusNode focusNode;

  @override
  ConsumerState<MockPlaceField> createState() => _MockPlaceFieldState();
}

class _MockPlaceFieldState extends ConsumerState<MockPlaceField> {
  /// Longer than typing or a suggestion adds at once, so it was pasted.
  static const _pastedLength = 8;

  final _controller = TextEditingController();
  String _before = '';
  String? _error;
  bool _reading = false;
  bool _touched = false;

  /// Only the latest text counts; an answer to an earlier one is dropped.
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    ref.listenManual(mockLocationProvider, (_, next) {
      final custom = next.value?.custom;
      if (_touched || custom == null) return;
      _touched = true;
      setState(() => _before = _controller.text = '$custom');
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static int _added(String before, String after) {
    final shorter = min(before.length, after.length);
    var start = 0;
    while (start < shorter && before[start] == after[start]) {
      start++;
    }
    var end = 0;
    while (end < shorter - start &&
        before[before.length - 1 - end] == after[after.length - 1 - end]) {
      end++;
    }
    return after.length - start - end;
  }

  void _changed(String text) {
    final pasted = _added(_before, text) >= _pastedLength;
    _before = text;
    setState(() {
      _turn++;
      _touched = true;
      _error = null;
      _reading = false;
    });
    if (pasted) unawaited(_use());
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isNotEmpty) _before = _controller.text = text;
    await _use(empty: text.isEmpty);
  }

  void _clear() {
    _before = '';
    _controller.clear();
    setState(() {
      _turn++;
      _touched = true;
      _error = null;
      _reading = false;
    });
    unawaited(ref.read(mockLocationProvider.notifier).clearCustom());
  }

  Future<void> _use({bool empty = false}) async {
    final strings = MockLocationStrings.of(context);
    final turn = ++_turn;
    final text = _controller.text.trim();
    _touched = true;
    if (empty || text.isEmpty) {
      setState(() {
        _reading = false;
        _error = empty ? strings.clipboardEmpty : null;
      });
      return;
    }
    setState(() {
      _error = null;
      _reading = true;
    });
    MockPoint? point;
    String? error;
    try {
      point = await ref.read(mockPlaceReaderProvider)(text);
      if (point == null) error = strings.noCoordinates;
    } catch (_) {
      error = strings.lookupFailed;
    }
    if (!mounted || turn != _turn) return;
    setState(() {
      _reading = false;
      _error = error;
    });
    if (point != null) {
      await ref.read(mockLocationProvider.notifier).setCustom(point);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = MockLocationStrings.of(context);
    return ListItem(
      title: TextField(
        controller: _controller,
        focusNode: widget.focusNode,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        autocorrect: false,
        minLines: 1,
        maxLines: 3,
        decoration: InputDecoration(
          labelText: strings.enter,
          helperText: _reading ? strings.reading : strings.enterHint,
          errorText: _error,
          errorMaxLines: 4,
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_controller.text.isNotEmpty)
                IconButton(
                  tooltip: strings.clear,
                  onPressed: _clear,
                  icon: const GlyphIcon(AppGlyphs.close),
                ),
              IconButton(
                tooltip: strings.paste,
                onPressed: () => unawaited(_paste()),
                icon: const GlyphIcon(AppGlyphs.paste),
              ),
            ],
          ),
        ),
        onChanged: _changed,
        onSubmitted: (_) => unawaited(_use()),
      ),
    );
  }
}
