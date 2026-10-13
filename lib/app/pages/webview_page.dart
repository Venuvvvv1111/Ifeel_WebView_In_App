
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

class WebViewPage extends StatefulWidget {
  WebViewPage({super.key});

  // Notifier to inform parent if login page is active
  final ValueNotifier<bool> isLoginPageNotifier = ValueNotifier(false);

  bool get isLoginPage => isLoginPageNotifier.value;

  @override
  State<WebViewPage> createState() => _WebViewPageState();
}

class _WebViewPageState extends State<WebViewPage> {
  late final WebViewController _controller;

  // ─────────────────────────────────────────────────────────────
  // Flutter Native TTS
  // ─────────────────────────────────────────────────────────────
  final FlutterTts _flutterTts = FlutterTts();

  Color _backgroundColor = Colors.black;

  @override
  void initState() {
    super.initState();

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.black,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
    );

    // Initialize TTS
    _initTts();

    late final PlatformWebViewControllerCreationParams params;

    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    final controller =
        WebViewController.fromPlatformCreationParams(params);

    // ─────────────────────────────────────────────────────────────
    // Existing JavaScript channel
    // ─────────────────────────────────────────────────────────────
    controller.addJavaScriptChannel(
      'Flutter',
      onMessageReceived: (message) {
        final url = message.message;

        debugPrint("SPA URL changed: $url");

        widget.isLoginPageNotifier.value =
            url.contains('/login') || url.contains('/register');
      },
    );

    // ─────────────────────────────────────────────────────────────
    // NEW: Native TTS JavaScript channel
    //
    // React sends:
    //
    // window.NativeTTS.postMessage(
    //   JSON.stringify({
    //     action: 'speak',
    //     text: 'Hello',
    //     lang: 'en-US',
    //     rate: 0.92,
    //     pitch: 1.06,
    //     volume: 1.0
    //   })
    // );
    //
    // or:
    //
    // window.NativeTTS.postMessage(
    //   JSON.stringify({
    //     action: 'stop'
    //   })
    // );
    // ─────────────────────────────────────────────────────────────
    controller.addJavaScriptChannel(
      'NativeTTS',
      onMessageReceived: (message) async {
        try {
          debugPrint(
            'NativeTTS message: ${message.message}',
          );

          final Map<String, dynamic> data =
              jsonDecode(message.message);

          final String action =
              data['action']?.toString() ?? '';

          // ─────────────────────────────────────────────
          // SPEAK
          // ─────────────────────────────────────────────
          if (action == 'speak') {
            final String text =
                data['text']?.toString() ?? '';

            if (text.trim().isEmpty) {
              return;
            }

            final String language =
                data['lang']?.toString() ?? 'en-US';

            final double rate =
                (data['rate'] ?? 0.92).toDouble();

            final double pitch =
                (data['pitch'] ?? 1.06).toDouble();

            final double volume =
                (data['volume'] ?? 1.0).toDouble();

            debugPrint(
              'TTS Speak: $text',
            );

            // Stop anything currently speaking
            await _flutterTts.stop();

            // Language
            await _flutterTts.setLanguage(language);

            // Speech speed
            await _flutterTts.setSpeechRate(rate);

            // Voice pitch
            await _flutterTts.setPitch(pitch);

            // Volume
            await _flutterTts.setVolume(volume);

            // Speak
            await _flutterTts.speak(text);

            return;
          }

          // ─────────────────────────────────────────────
          // STOP
          // ─────────────────────────────────────────────
          if (action == 'stop') {
            debugPrint('TTS Stop');

            await _flutterTts.stop();

            return;
          }
        } catch (e) {
          debugPrint(
            'NativeTTS error: $e',
          );
        }
      },
    );

    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (NavigationRequest request) async {
            debugPrint("URL => ${request.url}");

            // PDF detection
            if (request.url.contains(".pdf")) {
              final Uri url = Uri.parse(request.url);

              await launchUrl(
                url,
                mode: LaunchMode.externalApplication,
              );

              return NavigationDecision.prevent;
            }

            return NavigationDecision.navigate;
          },
          onProgress: (progress) =>
              debugPrint('Loading: $progress%'),
        ),
      )
      ..loadRequest(
        Uri.parse(
          'https://ifeelinapp.projexino.com/',
        ),
      );

    if (!kIsWeb && !Platform.isMacOS) {
      controller.setBackgroundColor(
        Colors.transparent,
      );
    }

    if (controller.platform is AndroidWebViewController) {
      AndroidWebViewController.enableDebugging(true);

      (controller.platform as AndroidWebViewController)
          .setMediaPlaybackRequiresUserGesture(false);
    }

    _controller = controller;

    requestPermissions();
  }

  // ─────────────────────────────────────────────────────────────
  // Initialize Flutter TTS
  // ─────────────────────────────────────────────────────────────
  Future<void> _initTts() async {
    try {
      await _flutterTts.setLanguage('en-US');

      await _flutterTts.setSpeechRate(0.35);

      await _flutterTts.setPitch(1.0);

      await _flutterTts.setVolume(1.0);

      // Android specific settings
      if (Platform.isAndroid) {
        await _flutterTts.awaitSpeakCompletion(false);

        await _flutterTts.setQueueMode(1);
      }

      debugPrint('Flutter TTS initialized');
    } catch (e) {
      debugPrint(
        'Flutter TTS initialization error: $e',
      );
    }
  }

  Future<void> requestPermissions() async {
    await [
      Permission.location,
      Permission.storage,
    ].request();
  }

  @override
  void dispose() {
    // Stop TTS when WebView page is destroyed
    _flutterTts.stop();

    widget.isLoginPageNotifier.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        if (await _controller.canGoBack()) {
          _controller.goBack();
          return false;
        }

        return true;
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        body: Container(
          color: _backgroundColor,
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top,
          ),
          child: WebViewWidget(
            controller: _controller,
          ),
        ),
      ),
    );
  }
}
