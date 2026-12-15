import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

String assetQrPayload(String assetCode) {
  if (!RegExp(r'^[A-Z0-9][A-Z0-9_-]{0,63}$').hasMatch(assetCode)) {
    throw const FormatException('Invalid QR asset code.');
  }
  return 'ASSETCARE:V1:$assetCode';
}

class AssetQr extends StatelessWidget {
  const AssetQr({super.key, required this.assetCode, this.size = 200});
  final String assetCode;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Asset QR code for $assetCode',
    child: Container(
      color: Colors.white,
      padding: const EdgeInsets.all(12),
      child: QrImageView(
        data: assetQrPayload(assetCode),
        version: QrVersions.auto,
        size: size,
        backgroundColor: Colors.white,
        errorCorrectionLevel: QrErrorCorrectLevel.M,
      ),
    ),
  );
}
