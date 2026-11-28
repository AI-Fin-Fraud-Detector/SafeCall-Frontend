import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import '../services/line_service.dart';
import '../services/language_mode.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _bindingLine = false;
  String? _message;
  String? _error;
  bool _loadingLineStatus = true;
  bool _lineBound = false;
  bool _savingLanguage = false;

  @override
    void initState() {
      super.initState();
      _loadLineStatus();
    }

    Future<void> _loadLineStatus() async {
      try {
        final bound = await LineService.I.getBindingStatus();

        if (!mounted) return;

        setState(() {
          _lineBound = bound;
          _loadingLineStatus = false;
        });
      } catch (e) {
        if (!mounted) return;

        setState(() {
          _loadingLineStatus = false;
          _error = '無法取得 LINE 綁定狀態：$e';
        });
      }
    }

  Future<void> _bindLine() async {
    if (_bindingLine) return;

    setState(() {
      _bindingLine = true;
      _message = null;
      _error = null;
    });

    try {
      final loginUrl = await LineService.I.getLoginUrl();

      if (!mounted) return;

      // Kebbi has no LINE app or browser, so the LINE Login URL is shown as a
      // QR code to scan with a phone. When the app itself runs on a phone, the
      // dialog also offers a button that opens the URL directly. Either way the
      // backend binds the account and the dialog polls status until then.
      final bound = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _LineQrDialog(url: loginUrl),
      );

      if (!mounted) return;

      // Cancel / expiry can close the dialog while a status poll is in flight,
      // so the binding may have completed anyway: re-check before reporting.
      var bindingCompleted = bound == true;
      if (!bindingCompleted) {
        await _loadLineStatus();
        if (!mounted) return;
        bindingCompleted = _lineBound;
      }

      setState(() {
        if (bindingCompleted) {
          _lineBound = true;
          _message = 'LINE 帳號已連結。';
        } else {
          _message = 'LINE 綁定未完成。';
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = 'LINE 綁定失敗：$e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _bindingLine = false;
        });
      }
    }
  }

  Future<void> _unbindLine() async {
    if (_bindingLine) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('解除 LINE 綁定'),
        content: const Text(
          '解除後將不再收到 LINE 詐騙警示，確定要解除綁定嗎？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('解除綁定'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _bindingLine = true;
      _message = null;
      _error = null;
    });

    try {
      await LineService.I.unbind();

      if (!mounted) return;

      setState(() {
        _lineBound = false;
        _message = 'LINE 帳號已解除綁定。';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = 'LINE 解除綁定失敗：$e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _bindingLine = false;
        });
      }
    }
  }

  Widget _buildSettingItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
    bool loading = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: kSeaBlue,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: loading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      icon,
                      size: 32,
                      color: iconColor,
                    ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.itim(
                      fontSize: 18,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: GoogleFonts.itim(
                      fontSize: 13,
                      color: textColor,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: iconColor,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changeLanguage(String mode) async {
    if (_savingLanguage || mode == LanguageMode.current.value) return;
    setState(() => _savingLanguage = true);
    try {
      await LanguageMode.set(mode);
      if (mounted) setState(() => _message = mode == LanguageMode.zhTW ? '已切換為中文模式' : 'Switched to English');
    } catch (e) {
      if (mounted) setState(() => _error = '語言設定失敗：$e');
    } finally {
      if (mounted) setState(() => _savingLanguage = false);
    }
  }

  Widget _buildLanguageSection() {
    return ValueListenableBuilder<String>(
      valueListenable: LanguageMode.current,
      builder: (context, mode, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '語言 / Language',
            style: GoogleFonts.itim(fontSize: 17, color: textColor),
          ),
          const SizedBox(height: 4),
          Text(
            '中文模式：用中文說話、中文 TTS 與中文介面；系統內部仍以英文判斷。',
            style: GoogleFonts.itim(fontSize: 13, color: textColor.withValues(alpha: 0.6)),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: LanguageMode.en, label: Text('English')),
              ButtonSegment(value: LanguageMode.zhTW, label: Text('繁體中文')),
            ],
            selected: {mode},
            onSelectionChanged: _savingLanguage
                ? null
                : (selection) => _changeLanguage(selection.first),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        leading: BackButton(
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          '設定',
          style: GoogleFonts.itim(
            fontSize: 24,
            color: textColor,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '通知',
              style: GoogleFonts.itim(
                fontSize: 17,
                color: textColor,
              ),
            ),

            const SizedBox(height: 12),

            _buildSettingItem(
              icon: _lineBound
                  ? Icons.check_circle_outline
                  : Icons.chat_bubble_outline,
              title: _lineBound
                  ? 'LINE 已連結'
                  : '綁定 LINE',
              subtitle: _loadingLineStatus
                  ? '正在檢查 LINE 綁定狀態…'
                  : _lineBound
                      ? 'LINE 帳號已連結至 SafeCall，點擊即可解除綁定'
                      : '將 LINE 帳號連結至 SafeCall',
              loading:
                  _bindingLine || _loadingLineStatus,
              onTap:
                  (_bindingLine || _loadingLineStatus)
                      ? null
                      : _lineBound
                          ? _unbindLine
                          : _bindLine,
            ),

            const SizedBox(height: 28),
            _buildLanguageSection(),

            if (_message != null) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _message!,
                  style: GoogleFonts.itim(
                    fontSize: 14,
                    color: textColor,
                  ),
                ),
              ),
            ],

            if (_error != null) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: GoogleFonts.itim(
                    fontSize: 14,
                    color: const Color(0xFFC62828),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shows a QR code for the LINE Login URL and closes itself with `true` once
/// the backend reports the account as bound, or `false` on cancel / expiry.
class _LineQrDialog extends StatefulWidget {
  const _LineQrDialog({required this.url});

  final String url;

  @override
  State<_LineQrDialog> createState() => _LineQrDialogState();
}

class _LineQrDialogState extends State<_LineQrDialog> {
  static const _pollInterval = Duration(seconds: 2);
  // The backend keeps the login state for 10 minutes; stop a bit earlier.
  static const _expiry = Duration(minutes: 9);

  late final DateTime _deadline = DateTime.now().add(_expiry);
  Timer? _timer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_pollInterval, (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_checking) return;

    if (DateTime.now().isAfter(_deadline)) {
      _timer?.cancel();
      if (mounted) Navigator.pop(context, false);
      return;
    }

    _checking = true;
    try {
      final bound = await LineService.I.getBindingStatus();
      if (bound && mounted) {
        _timer?.cancel();
        Navigator.pop(context, true);
      }
    } catch (_) {
      // transient network error: keep polling until the deadline
    } finally {
      _checking = false;
    }
  }

  Future<void> _openOnThisDevice() async {
    try {
      final launched = await launchUrl(
        Uri.parse(widget.url),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) throw Exception('無法開啟 LINE 登入頁面。');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('無法開啟 LINE 登入：$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: backgroundColor,
      title: Text(
        '綁定 LINE',
        style: GoogleFonts.itim(fontSize: 22, color: textColor),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            color: Colors.white,
            child: QrImageView(
              data: widget.url,
              size: 240,
              backgroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '請用手機掃描此 QR Code，登入 LINE 並允許存取。',
            textAlign: TextAlign.center,
            style: GoogleFonts.itim(fontSize: 15, color: textColor),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _openOnThisDevice,
            icon: const Icon(Icons.open_in_new),
            label: Text(
              '在此裝置開啟 LINE',
              style: GoogleFonts.itim(fontSize: 16, color: textColor),
            ),
          ),
          const SizedBox(height: 12),
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(
            '取消',
            style: GoogleFonts.itim(fontSize: 16, color: textColor),
          ),
        ),
      ],
    );
  }
}
