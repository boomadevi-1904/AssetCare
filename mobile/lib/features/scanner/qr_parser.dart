String parseAssetQr(String value) {
  final match = RegExp(r'^ASSETCARE:V1:([A-Z0-9][A-Z0-9_-]{0,63})$')
      .firstMatch(value);
  if (match == null) {
    throw const FormatException('Scan an AssetCare V1 asset QR code.');
  }
  return match.group(1)!;
}
