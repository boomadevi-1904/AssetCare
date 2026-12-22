import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../core/native/native_services.dart';
import '../../core/network/api_gateway.dart';
import '../assets/providers/assets_provider.dart';
import '../preparation/preparation_provider.dart';
import '../preparation/preparation_screen.dart';
import 'qr_parser.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({
    super.key,
    this.permissions,
    this.controller,
    this.previewBuilder,
  });
  final PermissionService? permissions;
  final MobileScannerController? controller;
  final Widget Function(MobileScannerController, ValueChanged<String>)?
  previewBuilder;
  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen>
    with WidgetsBindingObserver {
  late final _controller =
      widget.controller ??
      MobileScannerController(
        autoStart: false,
        formats: [BarcodeFormat.qrCode],
      );
  late final _permissions = widget.permissions ?? PermissionService();
  bool _starting = false;
  final _manual = TextEditingController();
  bool _ready = false, _busy = false, _active = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> _start() async {
    if (_starting) return;
    _starting = true;
    try {
      await _permissions.camera();
      if (!mounted || !_active) return;
      setState(() {
        _ready = true;
        _error = null;
      });
      await WidgetsBinding.instance.endOfFrame;
      if (mounted && _active) await _controller.start();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Camera unavailable or permission denied. Retry, open Settings, or enter the asset code manually.',
        );
      }
    } finally {
      _starting = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (!_active) {
      unawaited(_controller.stop());
    } else if (_ready && !_busy) {
      unawaited(_start());
    }
  }

  Future<void> _lookup(String input, {bool payload = true}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final code = parseAssetQr(
        payload ? input : 'ASSETCARE:V1:${input.trim().toUpperCase()}',
      );
      await _controller.stop();
      if (!mounted) return;
      final asset = await context.read<AssetsProvider>().api.byCode(code);
      if (!mounted) return;
      if (!asset.isActive) throw const ApiFailure('This asset is inactive.');
      final draft = context.read<PreparationProvider>();
      if (draft.hasDraft &&
          draft.asset != null &&
          draft.asset!.id != asset.id) {
        final replace = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Replace current preparation?'),
            content: const Text(
              'The previous preparation and photo will be discarded.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Replace'),
              ),
            ],
          ),
        );
        if (replace != true) return;
        await draft.discard();
      }
      if (!mounted) return;
      draft.select(asset);
      await Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => const PreparationScreen()),
      );
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is FormatException
              ? e.message
              : e is ApiFailure
              ? e.message
              : 'Asset lookup failed. Retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.dispose());
    _manual.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      const Text(
        'Scan an AssetCare V1 QR label. Camera access is used only for this scanner.',
      ),
      if (!kIsWeb) ...[
        if (_ready)
          SizedBox(
            height: 300,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (widget.previewBuilder != null)
                  widget.previewBuilder!(_controller, (value) {
                    if (!_busy && _active) unawaited(_lookup(value));
                  })
                else
                  MobileScanner(
                    controller: _controller,
                    onDetect: (capture) {
                      if (!_busy && _active) {
                        final values = capture.barcodes.where(
                          (b) => b.rawValue != null,
                        );
                        if (values.isNotEmpty) {
                          unawaited(_lookup(values.first.rawValue!));
                        }
                      }
                    },
                  ),
                IgnorePointer(
                  child: Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.green, width: 3),
                    ),
                  ),
                ),
              ],
            ),
          ),
        FilledButton(
          onPressed: _busy ? null : _start,
          child: const Text('Start / Retry scanner'),
        ),
        Row(
          children: [
            IconButton(
              tooltip: 'Flashlight',
              onPressed: _ready && !_busy
                  ? () async {
                      try {
                        await _controller.toggleTorch();
                      } catch (_) {}
                    }
                  : null,
              icon: const Icon(Icons.flash_on),
            ),
            IconButton(
              tooltip: 'Switch camera',
              onPressed: _ready && !_busy
                  ? () async {
                      try {
                        await _controller.switchCamera();
                      } catch (_) {}
                    }
                  : null,
              icon: const Icon(Icons.cameraswitch),
            ),
          ],
        ),
      ] else
        const Text(
          'Use Android for camera scanning; manual code lookup is available here.',
        ),
      TextField(
        controller: _manual,
        decoration: const InputDecoration(labelText: 'Manual asset code'),
      ),
      OutlinedButton(
        onPressed: _busy ? null : () => _lookup(_manual.text, payload: false),
        child: const Text('Find Asset'),
      ),
      if (_busy) const Center(child: CircularProgressIndicator()),
      if (_error != null) Text(_error!),
      TextButton(
        onPressed: () => _permissions.settings(),
        child: const Text('Open Settings'),
      ),
    ],
  );
}
