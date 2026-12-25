import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';

import '../providers/auth_provider.dart';

String _t(BuildContext c, String en, String ar) =>
    Localizations.localeOf(c).languageCode == 'ar' ? ar : en;

class WhatsAppButton extends StatelessWidget {
  const WhatsAppButton({super.key, required this.onPressed});
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 54),
      backgroundColor: const Color(0xff08785a),
      foregroundColor: Colors.white,
    ),
    onPressed: onPressed,
    icon: SvgPicture.asset(
      'assets/branding/whatsapp.svg',
      height: 24,
      colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
    ),
    label: Text(_t(context, 'Verify with WhatsApp', 'تأكيد عبر واتساب')),
  );
}

Future<String?> pendingRecoveryToken(String phone, String? owner) async {
  try {
    final normalizedPhone = PhoneNumberUtils.canonicalize(phone);
    final saved = await const FlutterSecureStorage().read(
      key: 'wa.pending.recovery',
    );
    if (saved == null) return null;
    final data = jsonDecode(saved) as Map<String, dynamic>;
    if (data['owner'] == owner &&
        data['phone'] == normalizedPhone &&
        DateTime.parse(data['expiresAt']).isAfter(DateTime.now())) {
      return data['recoveryToken'] as String?;
    }
  } catch (_) {
    // A missing or unreadable entry cannot authorize recovery.
  }
  return null;
}

Future<String?> verifyWhatsApp(
  BuildContext context,
  String phone,
  String purpose, {
  String? password,
  String? recoveryToken,
  ValueChanged<String>? restoreRecovery,
}) {
  final auth = context.read<AuthProvider>();
  final normalizedPhone = PhoneNumberUtils.canonicalize(phone);
  return Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) => _Waiting(
        auth,
        normalizedPhone,
        purpose,
        password,
        recoveryToken,
        restoreRecovery,
      ),
    ),
  );
}

class _Waiting extends StatefulWidget {
  const _Waiting(
    this.auth,
    this.phone,
    this.purpose,
    this.password,
    this.recoveryToken,
    this.restoreRecovery,
  );
  final String? recoveryToken;
  final ValueChanged<String>? restoreRecovery;
  final AuthProvider auth;
  final String phone, purpose;
  final String? password;
  @override
  State<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<_Waiting> with WidgetsBindingObserver {
  final storage = const FlutterSecureStorage();
  Map<String, dynamic>? pending;
  Timer? poll, tick;
  int delay = 1;
  bool phoneRequired = false;
  String? phoneShareRequest;
  bool active = true,
      loading = true,
      checking = false,
      done = false,
      offline = false,
      unavailable = false,
      expired = false,
      failed = false;
  late final owner = widget.auth.user?.id;
  String get key => 'wa.pending.${widget.purpose}';
  int get seconds => pending == null
      ? 0
      : max(
          0,
          DateTime.parse(pending!['expiresAt'])
              .difference(DateTime.now())
              .inSeconds,
        );
  Map<String, dynamic> get proof => {
    'id': pending!['id'],
    'credential': pending!['credential'],
  };
  String t(String en, String ar) => _t(context, en, ar);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) start();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    poll?.cancel();
    tick?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    poll?.cancel();
    if (active) {
      delay = 1;
      check();
    }
  }

  Future<void> start() async {
    setState(() {
      loading = true;
      phoneRequired = false;
      phoneShareRequest = null;
      failed = false;
      expired = false;
      offline = false;
      unavailable = false;
    });
    try {
      final language = Localizations.localeOf(context).languageCode;
      final saved = await storage.read(key: key);
      final cached = saved == null
          ? null
          : jsonDecode(saved) as Map<String, dynamic>;
      final restore =
          cached != null &&
          cached['owner'] == owner &&
          cached['phone'] == widget.phone &&
          (widget.purpose != 'recovery' || cached['recoveryToken'] is String) &&
          DateTime.parse(cached['expiresAt']).isAfter(DateTime.now());
      if (restore) {
        pending = cached;
        if (mounted && widget.purpose == 'recovery') {
          widget.restoreRecovery?.call(cached['recoveryToken'] as String);
        }
      } else {
        var session = await storage.read(key: 'wa.session');
        if (session == null) {
          final random = Random.secure();
          session = base64UrlEncode(
            List.generate(24, (_) => random.nextInt(256)),
          );
          await storage.write(key: 'wa.session', value: session);
        }
        final data = await widget.auth.repository.whatsapp('', {
          'phone': widget.phone,
          'purpose': widget.purpose,
          'language': language == 'ar' ? 'ar' : 'en',
          'session': session,
          if (widget.password != null) 'currentPassword': widget.password,
        });
        pending = {
          ...data,
          'owner': owner,
          'phone': widget.phone,
          if (widget.recoveryToken != null)
            'recoveryToken': widget.recoveryToken,
        };
        await storage.write(key: key, value: jsonEncode(pending));
      }
      if (!mounted || done) return;
      setState(() => loading = false);
      tick?.cancel();
      tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || done) return;
        if (seconds <= 0) {
          expire();
        } else if (active) {
          setState(() {});
        }
      });
      if (!restore && active) await open();
      await check();
    } catch (_) {
      if (mounted && !done) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  Future<void> open({bool includeMessage = true}) async {
    try {
      final url = Uri.parse(pending!['link']);
      if (url.origin != 'https://wa.me' ||
          url.path != '/201094096834' ||
          url.userInfo.isNotEmpty) {
        throw const FormatException();
      }
      final ok = await launchUrl(
        includeMessage ? url : Uri.https(url.host, url.path),
        mode: LaunchMode.externalNonBrowserApplication,
      );
      if (mounted) setState(() => unavailable = !ok);
    } catch (_) {
      if (mounted) setState(() => unavailable = true);
    }
  }

  String phoneShareInstructions() {
    switch (phoneShareRequest) {
      case 'PENDING':
        return t(
          'WhatsApp hid your number. Wait for the sharing prompt in the Yalla 5roga chat.',
          'واتساب أخفى رقمك. استنى طلب مشاركة الرقم في محادثة يلا خروجة.',
        );
      case 'ACCEPTED':
        return t(
          'In the Yalla 5roga chat, tap Share Contact Info to send your own WhatsApp number. Return here and resend the verification message.',
          'في محادثة يلا خروجة، اضغط مشاركة معلومات الاتصال لإرسال رقم واتساب بتاعك. ارجع هنا وأعد إرسال رسالة التأكيد.',
        );
      default:
        return t(
          'WhatsApp hid your number. If Share Contact Info appears in the chat, use it to share your own number, then resend the verification message. If the prompt is missing, start a new request.',
          'واتساب أخفى رقمك. لو ظهر زر مشاركة معلومات الاتصال في المحادثة، شارك رقمك وبعدها أعد إرسال رسالة التأكيد. لو الزر مش ظاهر، ابدأ طلب جديد.',
        );
    }
  }

  void expire() {
    tick?.cancel();
    poll?.cancel();
    setState(() => expired = true);
  }

  Future<void> check() async {
    if (!mounted ||
        !active ||
        done ||
        loading ||
        checking ||
        pending == null ||
        failed ||
        expired) {
      return;
    }
    if (seconds <= 0) {
      expire();
      return;
    }
    checking = true;
    poll?.cancel();
    try {
      final result = await widget.auth.repository.whatsapp('/status', proof);
      if (!mounted || done || expired || !active) return;
      offline = false;
      phoneRequired = result['phoneRequired'] == true;
      final request = result['phoneShareRequest'];
      phoneShareRequest = request is String ? request : null;
      if (result['state'] == 'VERIFIED') {
        if (widget.auth.user?.id != owner) {
          setState(() => failed = true);
          return;
        }
        setState(() => done = true);
        tick?.cancel();
        final token = '${pending!['id']}.${pending!['credential']}';
        await storage.delete(key: key).catchError((_) {});
        await Future<void>.delayed(const Duration(milliseconds: 650));
        if (mounted) Navigator.of(context).pop(token);
        return;
      }
      if (result['state'] == 'EXPIRED') {
        expire();
        return;
      }
      if (result['state'] != 'PENDING') {
        setState(() => failed = true);
        tick?.cancel();
        return;
      }
    } catch (_) {
      offline = true;
    } finally {
      checking = false;
    }
    if (mounted && active && !done && !expired && !failed) {
      setState(() {});
      poll = Timer(Duration(seconds: delay), check);
      delay = min(8, delay * 2);
    }
  }

  Future<void> cancel([bool retry = false]) async {
    if (done) return;
    done = true;
    tick?.cancel();
    poll?.cancel();
    try {
      if (pending != null) {
        await widget.auth.repository
            .whatsapp('/cancel', proof)
            .timeout(const Duration(seconds: 3));
      }
    } catch (_) {}
    try {
      await storage.delete(key: key);
    } catch (_) {}
    if (!mounted) return;
    if (retry) {
      pending = null;
      done = false;
      delay = 1;
      await start();
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = expired || failed;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !loading) cancel();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (done)
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 400),
                      builder: (_, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: const Icon(
                        Icons.check_circle,
                        color: Colors.green,
                        size: 72,
                      ),
                    )
                  else if (error)
                    const Icon(Icons.error_outline, size: 48)
                  else
                    const CircularProgressIndicator(),
                  const SizedBox(height: 24),
                  Text(
                    done
                        ? t('Verified', 'تم التأكيد')
                        : expired
                        ? t('Verification expired', 'انتهت مدة التأكيد')
                        : failed
                        ? t(
                            'Verification unavailable. Try again.',
                            'التأكيد غير متاح. حاول مرة أخرى.',
                          )
                        : t(
                            'Waiting for WhatsApp verification',
                            'في انتظار التأكيد عبر واتساب',
                          ),
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  if (!done && !loading) ...[
                    if (error)
                      FilledButton(
                        onPressed: () => cancel(true),
                        child: Text(t('Try again', 'حاول مرة أخرى')),
                      )
                    else ...[
                      Text(
                        phoneRequired
                            ? phoneShareInstructions()
                            : t(
                                'Send the prefilled message, then return here. Never forward it.',
                                'ابعت الرسالة الجاهزة وارجع هنا. ما تشاركهاش مع أي حد.',
                              ),
                        textAlign: TextAlign.center,
                      ),
                      Text(
                        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
                        textDirection: TextDirection.ltr,
                      ),
                      if (unavailable)
                        Text(
                          t(
                            'Install WhatsApp or enable opening WhatsApp links.',
                            'ثبّت واتساب أو فعّل فتح روابط واتساب.',
                          ),
                        ),
                      if (offline)
                        Text(t('Reconnecting…', 'جارٍ إعادة الاتصال…')),
                      FilledButton(
                        onPressed: () => open(includeMessage: !phoneRequired),
                        child: Text(
                          phoneRequired
                              ? t(
                                  'Open Yalla 5roga chat',
                                  'افتح محادثة يلا خروجة',
                                )
                              : t(
                                  'Open WhatsApp Again',
                                  'افتح واتساب مرة أخرى',
                                ),
                        ),
                      ),
                      if (phoneRequired)
                        TextButton(
                          onPressed: () => open(),
                          child: Text(
                            t(
                              'Resend verification message',
                              'إعادة إرسال رسالة التأكيد',
                            ),
                          ),
                        ),
                      if (phoneRequired && phoneShareRequest == 'UNAVAILABLE')
                        TextButton(
                          onPressed: () => cancel(true),
                          child: Text(
                            t('Start a new request', 'ابدأ طلب جديد'),
                          ),
                        ),
                      TextButton(
                        onPressed: check,
                        child: Text(t('Check Verification', 'تحقق الآن')),
                      ),
                    ],
                    TextButton(
                      onPressed: () => cancel(),
                      child: Text(t('Cancel Verification', 'إلغاء التأكيد')),
                    ),
                    if (widget.purpose != 'delete')
                      TextButton(
                        onPressed: () => cancel(),
                        child: Text(
                          t('Change Phone Number', 'تغيير رقم الهاتف'),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
