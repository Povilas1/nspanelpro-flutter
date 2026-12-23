import 'package:flutter/material.dart';

import '../config/settings.dart';
import '../l10n/strings.dart';
import 'theme.dart';

/// Where is Home Assistant, and who are we. Shown once, and again on a
/// rejected token or a two-finger hold on the dashboard.
class SetupScreen extends StatefulWidget {
  const SetupScreen({
    super.key,
    this.initial,
    this.message,
    required this.onSaved,
  });
  final Settings? initial;
  final String? message;
  final ValueChanged<Settings> onSaved;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  late final _url = TextEditingController(
    text: widget.initial?.url ?? 'http://homeassistant.local:8123',
  );
  late final _dash = TextEditingController(
    text: widget.initial?.dashboard ?? '',
  );
  late final _textSize = TextEditingController(
    text: '${widget.initial?.textSize ?? 100}',
  );
  final _token = TextEditingController();
  String? _err;

  @override
  void initState() {
    super.initState();
    _err = widget.message;
  }

  @override
  void dispose() {
    for (final c in [
      _url,
      _dash,
      _textSize,
      _token,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final token = _token.text.trim().isEmpty
        ? (widget.initial?.token ?? '')
        : _token.text.trim();
    if (_url.text.trim().isEmpty || token.isEmpty) {
      setState(() => _err = L.of(context).setupBothNeeded);
      return;
    }
    final s = Settings(
      url: _url.text.trim(),
      token: token,
      dashboard: _dash.text.trim(),
      cachedConfig: widget.initial?.cachedConfig,
      textSize: int.tryParse(_textSize.text.trim()) ??
          widget.initial?.textSize ??
          100,
      language: widget.initial?.language ?? '',
      haLanguage: widget.initial?.haLanguage ?? '',
      popupTimeout: widget.initial?.popupTimeout ?? 30,
      lightTheme: widget.initial?.lightTheme ?? false,
    );
    s.save();
    widget.onSaved(s);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final field = InputDecoration(
      filled: true,
      fillColor: Ns.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.all(12),
    );
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            Text(
              t.setupTitle,
              style: TextStyle(
                color: Ns.text,
                fontSize: 21,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              t.setupIntro,
              style: TextStyle(color: Ns.muted, fontSize: 14, height: 1.45),
            ),
            const SizedBox(height: 16),
            Text(
              t.setupUrl,
              style: TextStyle(color: Ns.muted, fontSize: 13),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: field,
            ),
            const SizedBox(height: 12),
            Text(
              widget.initial == null
                  ? t.setupToken
                  : t.setupNewToken,
              style: TextStyle(color: Ns.muted, fontSize: 13),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _token,
              maxLines: 3,
              decoration: field,
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            Text(
              t.setupDashboard,
              style: TextStyle(color: Ns.muted, fontSize: 13),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _dash,
              decoration: field.copyWith(hintText: '${t.setupExample} nspanel'),
            ),
            const SizedBox(height: 12),
            Text(
              t.setupTextSize(Settings.minTextSize, Settings.maxTextSize),
              style: TextStyle(color: Ns.muted, fontSize: 13),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _textSize,
              keyboardType: TextInputType.number,
              decoration: field.copyWith(hintText: '100'),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 18,
              child: Text(
                _err ?? '',
                style: const TextStyle(color: Ns.danger, fontSize: 13),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 56,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Ns.amber,
                  foregroundColor: Ns.on(Ns.amber),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: _save,
                child: Text(t.setupConnect),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
