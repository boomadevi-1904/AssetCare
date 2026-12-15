# Asset QR payload contract

The versioned format is:

```text
ASSETCARE:V1:AST-001
```

Only the assetCode changes. Generated codes use uppercase letters, digits, hyphens
and underscores, start with a letter/digit, and are at most 64 characters. The
Flutter assetQrPayload function validates this contract; qr_flutter renders the
result dynamically on the detail screen with a white quiet zone. ADMIN also has
a larger preview. No password, JWT, user identity or database UUID is encoded.

assetCode is unique and immutable through PATCH. Deactivation preserves the row
and code, so a printed label remains associated with the same asset and works
again after reactivation. An inactive asset is visible only to ADMIN; TECHNICIAN
lookup returns 404.

## Future Day 3 scanner

The future scanner should split the string into exactly three colon-delimited
parts, require ASSETCARE and supported version V1, validate the final code using
the same allowed-character/length rules, then call:

```text
GET /api/assets/code/<URL-encoded-assetCode>
Authorization: Bearer <access-token>
```

The server authenticates the user and applies active-asset visibility. A QR code is
an identifier, not proof of authorization or authenticity. Reject unsupported
versions/arbitrary URLs rather than following them. Versioning permits a future
format to coexist with existing labels. Camera scanning, scanner permissions,
printing/export workflows and inspection submission are not implemented today.
