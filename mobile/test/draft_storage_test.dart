import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:assetcare/core/native/draft_storage_io.dart';

const ownerA = '11111111-1111-4111-8111-111111111111';
const ownerB = '22222222-2222-4222-8222-222222222222';
const name = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.jpg';

class PausedPhoto extends XFile {
  PausedPhoto() : super('synthetic');
  final entered = Completer<void>(), release = Completer<Uint8List>();
  @override
  Future<int> length() async => 4;
  @override
  Future<Uint8List> readAsBytes() {
    entered.complete();
    return release.future;
  }
}

void main() {
  late Directory support;
  late DraftStorage first, second;
  setUp(() async {
    support = await Directory.systemTemp.createTemp('assetcare-storage-test-');
    first = DraftStorage(supportDirectory: () async => support);
    second = DraftStorage(supportDirectory: () async => support);
  });
  tearDown(() async {
    await support.delete(recursive: true);
  });
  Future<File> orphan(String scope, {String filename = name}) async {
    final directory = Directory('${support.path}/preparation/$scope');
    await directory.create(recursive: true);
    return File('${directory.path}/$filename')
      ..writeAsBytesSync([255, 216, 255, 0]);
  }

  test('cleans abandoned owner scopes and partial writes; preserves live drafts, foreign and unknown files', () async {
    final stale = await orphan('$ownerA-deadbeef');
    final partial = await orphan('$ownerA-cafebabe', filename: '$name.part');
    final foreign = await orphan('$ownerB-deadbeef');
    final unknown = await orphan(
      '$ownerA-facefeed',
      filename: 'user-notes.txt',
    );
    await first.openScope(ownerA, '$ownerA-aaaaaaaa');
    final saved = await first.save(
      '$ownerA-aaaaaaaa',
      XFile.fromData(Uint8List.fromList([255, 216, 255, 0])),
    );
    await second.cleanupOwner(ownerA);
    expect(await stale.exists(), false);
    expect(await partial.exists(), false);
    expect(await foreign.exists(), true);
    expect(await unknown.exists(), true);
    expect(await File(saved).exists(), true);
    await first.closeScope('$ownerA-aaaaaaaa');
  });
  test('separate live providers preserve each other and cannot delete or read foreign paths', () async {
    await first.openScope(ownerA, '$ownerA-aaaaaaaa');
    await second.openScope(ownerB, '$ownerB-bbbbbbbb');
    final photo = XFile.fromData(Uint8List.fromList([255, 216, 255, 0]));
    final a = await first.save('$ownerA-aaaaaaaa', photo),
        b = await second.save('$ownerB-bbbbbbbb', photo);
    await expectLater(
      first.read('$ownerA-aaaaaaaa', b),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(
      first.read('$ownerB-bbbbbbbb', b),
      throwsA(isA<FileSystemException>()),
    );
    expect(await second.read('$ownerB-bbbbbbbb', b), hasLength(4));
    await first.remove('$ownerA-aaaaaaaa', b);
    await first.clear('$ownerB-bbbbbbbb');
    await first.cleanupOwner(ownerA);
    expect(await File(a).exists(), true);
    expect(await File(b).exists(), true);
    await first.closeScope('$ownerA-aaaaaaaa');
    expect(await File(a).exists(), false);
    expect(await File(b).exists(), true);
    await second.closeScope('$ownerB-bbbbbbbb');
  });
  test('cleanup serializes behind a live capture; discard keeps the scope reusable', () async {
    final scope = '$ownerA-aaaaaaaa';
    await first.openScope(ownerA, scope);
    final photo = PausedPhoto();
    final save = first.save(scope, photo);
    await photo.entered.future;
    var cleaned = false;
    final cleanup = second.cleanupOwner(ownerA).then((_) => cleaned = true);
    await Future<void>.delayed(Duration.zero);
    expect(cleaned, false);
    photo.release.complete(Uint8List.fromList([255, 216, 255, 0]));
    final path = await save;
    await cleanup;
    expect(await File(path).exists(), true);
    await first.clear(scope);
    expect(await File(path).exists(), false);
    final next = await first.save(
      scope,
      XFile.fromData(Uint8List.fromList([255, 216, 255, 0])),
    );
    expect(await File(next).exists(), true);
    await first.closeScope(scope);
    await expectLater(
      first.save(scope, XFile.fromData(Uint8List.fromList([255, 216, 255, 0]))),
      throwsA(isA<FileSystemException>()),
    );
  });
  test('does not follow scope or file symlinks and rejects traversal/foreign ownership', () async {
    final outside = File('${support.path}/keep.jpg');
    await outside.writeAsBytes([1, 2, 3]);
    final root = Directory('${support.path}/preparation');
    await root.create();
    await Link('${root.path}/$ownerA-deadbeef').create(support.path);
    final scopeDir = Directory('${root.path}/$ownerA-facefeed');
    await scopeDir.create();
    await Link('${scopeDir.path}/$name').create(outside.path);
    await first.cleanupOwner(ownerA);
    expect(await outside.exists(), true);
    await expectLater(
      first.openScope(ownerA, '../outside'),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(
      first.openScope(ownerA, '$ownerB-aaaaaaaa'),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(
      first
          .openScope(ownerA, '$ownerA-deadbeef')
          .then(
            (_) => first.save(
              '$ownerA-deadbeef',
              XFile.fromData(Uint8List.fromList([255, 216, 255, 0])),
            ),
          ),
      throwsA(isA<FileSystemException>()),
    );
    await first.closeScope('$ownerA-deadbeef').catchError((Object _) {});
  });
  test('cleanup leaves other live scopes of the same owner intact', () async {
    await first.openScope(ownerA, '$ownerA-aaaaaaaa');
    await second.openScope(ownerA, '$ownerA-bbbbbbbb');
    final path = await first.save(
      '$ownerA-aaaaaaaa',
      XFile.fromData(Uint8List.fromList([255, 216, 255, 0])),
    );
    await second.cleanupOwner(ownerA);
    expect(await File(path).exists(), true);
    await second.closeScope('$ownerA-bbbbbbbb');
    await first.closeScope('$ownerA-aaaaaaaa');
  });
}
