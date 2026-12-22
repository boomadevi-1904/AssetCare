import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart';

import '../../core/database/local_record.dart';
import '../../core/network/api_gateway.dart';
import '../../core/storage/evidence_files.dart';
import '../inspections/inspection_validation.dart';
import '../inspections/inspections_api.dart';

class SyncProvider extends ChangeNotifier {
  SyncProvider({
    required this.store,
    required this.transport,
    required this.files,
    required this.authorized,
    this.listenConnectivity = true,
    this.localOnly = false,
    this.clock = DateTime.now,
    Random? random,
  }) : random = random ?? Random();
  final InspectionStore store;
  final InspectionTransport transport;
  final EvidenceFiles files;
  final bool Function() authorized;
  final bool listenConnectivity, localOnly;
  final DateTime Function() clock;
  final Random random;
  List<LocalInspection> records = [];
  bool online = false, running = false, _disposed = false, autoSync = true;
  bool _authenticationBlocked = false;
  int _reachabilityFailures = 0;
  String? message;
  DateTime? lastSuccess;
  Future<void>? _worker;
  Timer? _retry;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  int get pending => records
      .where((r) => ![SyncState.draft, SyncState.synced].contains(r.state))
      .length;
  int get failed => records
      .where(
        (r) => [
          SyncState.retryableFailure,
          SyncState.actionRequired,
        ].contains(r.state),
      )
      .length;
  bool get _current => !_disposed && authorized();
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    try {
      records = await store.records();
      for (final record in records.where((r) => r.state == SyncState.syncing)) {
        record.state = SyncState.retryableFailure;
        record.uncertain = true;
        record.error = localOnly
            ? 'Interrupted local submission; checking SQLite before retry.'
            : 'Interrupted submission; checking server before retry.';
        record.nextAttempt = null;
        await store.put(record);
      }
      final metadata = await store.cached('sync');
      if (metadata.isNotEmpty) {
        lastSuccess = DateTime.tryParse(
          metadata.first['lastSuccess'] as String? ?? '',
        );
        autoSync = metadata.first['autoSync'] != false;
      }
      if (_disposed) return;
      if (listenConnectivity && !localOnly) {
        _connectivity = Connectivity().onConnectivityChanged.listen((_) {
          if (autoSync) unawaited(sync());
        });
      }
      _changed();
      if (localOnly) {
        autoSync = false;
        await sync();
      } else if (autoSync) {
        await sync();
      }
    } catch (_) {
      message = 'Private local storage could not be opened. Retry before capturing more work.';
      _changed();
    }
  }

  Future<void> refresh() async {
    records = await store.records();
    _changed();
  }

  Future<void> setAutoSync(bool value) async {
    if (localOnly) return;
    autoSync = value;
    await store.cache('sync', 'settings', {
      'autoSync': autoSync,
      'lastSuccess': lastSuccess?.toIso8601String(),
    });
    _changed();
    if (value) await sync();
  }

  Future<void> save(
    LocalInspection record, {
    required bool queue,
    bool synchronize = true,
  }) async {
    if (!_current || record.ownerId != store.ownerId) {
      throw StateError('Sign in as the inspection owner.');
    }
    final previous = (await store.records())
        .where((r) => r.id == record.id)
        .firstOrNull;
    if (previous != null && !previous.editable) {
      throw StateError('Queued or uncertain evidence cannot be edited.');
    }
    if (queue) {
      final errors = validateInspection(
        record.payload,
        record.photos.length,
        allowUnavailableLocation: localOnly,
      );
      if (errors.isNotEmpty) throw StateError(errors.join('\n'));
    }
    record.state = queue ? SyncState.queued : SyncState.draft;
    record.updatedAt = clock().toUtc();
    await store.put(record);
    await refresh();
    message = queue
        ? 'Saved offline. Waiting for synchronization.'
        : 'Saved as draft.';
    _changed();
    if (queue && localOnly) await sync();
    if (queue && !localOnly && autoSync && synchronize) unawaited(sync());
  }

  Future<void> discard(LocalInspection record) async {
    if (localOnly && record.state == SyncState.synced) {
      throw StateError('Submitted demo evidence must be preserved.');
    }
    if (!_current ||
        record.ownerId != store.ownerId ||
        record.uncertain ||
        record.state == SyncState.syncing) {
      throw StateError('Reconcile this submission before discarding.');
    }
    await files.remove(record.id, record.photos);
    await store.remove(record.id);
    await refresh();
  }

  Future<void> retry(LocalInspection record) async {
    if (!_current ||
        record.state == SyncState.synced ||
        record.state == SyncState.draft ||
        running) {
      return;
    }
    record.nextAttempt = null;
    record.state = SyncState.queued;
    await store.put(record);
    await sync();
  }

  Future<void> sync() {
    if (_worker != null) return _worker!;
    final work = localOnly ? _commitLocal() : _run();
    _worker = work;
    return work.whenComplete(() {
      _worker = null;
    });
  }

  Future<void> _commitLocal() async {
    if (!_current) return;
    running = true;
    _changed();
    try {
      for (final row in await store.records()) {
        if (!_current) break;
        if ([SyncState.draft, SyncState.synced].contains(row.state)) continue;
        try {
          var saved = await transport.reconcile(row.id);
          if (saved == null) {
            final photos = <Uint8List>[];
            for (var i = 0; i < row.photos.length; i++) {
              final bytes = await files.read(row.id, row.photos[i]);
              if (row.photoChecksums.length != row.photos.length ||
                  sha256.convert(bytes).toString() != row.photoChecksums[i]) {
                throw StateError('Photo checksum mismatch.');
              }
              photos.add(bytes);
            }
            if (!_current) break;
            saved = await transport.submit(row, photos);
          }
          row.server = saved;
          row.state = SyncState.synced;
          row.uncertain = false;
          row.error = null;
          await store.cache('inspections', row.id, saved);
          message = 'Submitted locally. Awaiting admin review.';
        } catch (error) {
          row.state = SyncState.actionRequired;
          row.error = error is ApiFailure ? error.message : 'Local submission failed. Evidence is retained; retry after checking storage.';
          message = row.error;
        }
        await store.put(row);
      }
    } finally {
      running = false;
      if (!_disposed) await refresh();
    }
  }

  Future<void> _run() async {
    if (!_current || _authenticationBlocked) return;
    running = true;
    message = null;
    _retry?.cancel();
    _changed();
    try {
      await transport.authorize();
      if (!_current) return;
      online = true;
      _reachabilityFailures = 0;
      final rows = await store.records();
      for (final row in rows) {
        if (!_current) break;
        if (row.ownerId != store.ownerId ||
            ![
              SyncState.queued,
              SyncState.retryableFailure,
            ].contains(row.state) ||
            (row.nextAttempt?.isAfter(clock()) ?? false)) {
          continue;
        }
        row.state = SyncState.syncing;
        row.uncertain =
            true; // Durable before any HTTP request; process death is safe.
        await store.put(row);
        try {
          var server = await transport.reconcile(row.id);
          if (!_current) break;
          if (server == null) {
            final errors = validateInspection(row.payload, row.photos.length);
            if (errors.isNotEmpty) {
              row.uncertain = false;
              throw StateError('Inspection evidence is incomplete.');
            }
            final photos = <Uint8List>[];
            try {
              for (var i = 0; i < row.photos.length; i++) {
                final bytes = await files.read(row.id, row.photos[i]);
                if (row.photoChecksums.length > i &&
                    sha256.convert(bytes).toString() != row.photoChecksums[i]) {
                  throw StateError('Evidence changed.');
                }
                photos.add(bytes);
              }
            } catch (_) {
              row.uncertain = false;
              throw StateError(
                'A private evidence file is missing. Contact ADMIN before discarding.',
              );
            }
            if (!_current) break;
            server = await transport.submit(row, photos);
          }
          if (!_current) break;
          // Verify server identity before considering the uncertain commit resolved.
          if (!serverMatches(row, server)) {
            throw StateError(
              'Server confirmation does not match the inspection owner.',
            );
          }
          row.server = server;
          row.state = SyncState.synced;
          row.uncertain = false;
          row.error = null;
          row.nextAttempt = null;
          await store.cache('inspections', server['id'] as String, server);
          lastSuccess = clock().toUtc();
          await store.cache('sync', 'settings', {
            'lastSuccess': lastSuccess!.toIso8601String(),
            'autoSync': autoSync,
          });
          message = 'Submitted successfully.';
        } catch (error) {
          if (!_current) break;
          row.attempts++;
          final status = error is ApiFailure ? error.status : null;
          final authFailure = status == 401 || status == 403;
          final permanent =
              error is StateError ||
              [400, 404, 413, 415, 422].contains(status) ||
              (error is ApiFailure && error.code == 'ASSET_INACTIVE');
          // A rejected request is known not to have persisted. 409 remains uncertain.
          if (permanent && error is ApiFailure) row.uncertain = false;
          row.state = permanent
              ? SyncState.actionRequired
              : SyncState.retryableFailure;
          row.error = authFailure
              ? 'Sign in again as this owner before synchronizing.'
              : permanent
              ? 'Synchronization requires attention. Check evidence and ask ADMIN for help.'
              : status == 409
              ? 'Server conflict. Reconcile before changing this inspection.'
              : 'Submission not confirmed. Evidence retained for retry.';
          final seconds =
              min(900, 5 * (1 << min(row.attempts, 8))) + random.nextInt(5);
          row.nextAttempt = clock().add(Duration(seconds: seconds));
          await store.put(row);
          if (authFailure) {
            _authenticationBlocked = true;
            message = row.error;
            break;
          }
          if (status == null && error is ApiFailure) online = false;
        }
        row.updatedAt = clock().toUtc();
        await store.put(row);
      }
    } catch (error) {
      online = false;
      _reachabilityFailures++;
      if (error is ApiFailure && [401, 403].contains(error.status)) {
        _authenticationBlocked = true;
      }
      message = error is ApiFailure && error.status == 401
          ? 'Sign in again to synchronize. Pending work is retained.'
          : 'Backend unavailable. Pending work is retained.';
    } finally {
      running = false;
      if (!_disposed) {
        try {
          await refresh();
        } catch (_) {
          message = 'Local storage unavailable. Retry without deleting application data.';
        }
        final due =
            records
                .where(
                  (r) =>
                      r.state == SyncState.retryableFailure &&
                      r.nextAttempt != null,
                )
                .map((r) => r.nextAttempt!)
                .toList()
              ..sort();
        final queued = records.any((r) => r.state == SyncState.queued);
        if (autoSync &&
            _current &&
            !_authenticationBlocked &&
            (due.isNotEmpty || queued)) {
          final delay = queued
              ? online
                    ? Duration.zero
                    : Duration(
                        seconds:
                            min(900, 5 * (1 << min(_reachabilityFailures, 8))) +
                            random.nextInt(5),
                      )
              : due.first.difference(clock());
          _retry = Timer(
            delay.isNegative ? const Duration(seconds: 10) : delay,
            () => unawaited(sync()),
          );
        }
        _changed();
      }
    }
  }

  static bool serverMatches(LocalInspection row, Map<String, dynamic> server) {
    if (server['clientSubmissionId'] != row.id ||
        server['technicianId'] != row.ownerId) {
      return false;
    }
    for (final key in [
      'assetId',
      'condition',
      'remarks',
      'maintenanceRequired',
    ]) {
      if (server[key] != row.payload[key]) return false;
    }
    for (final key in ['latitude', 'longitude', 'locationAccuracy']) {
      final remote = num.tryParse(server[key].toString());
      final local = num.tryParse(row.payload[key].toString());
      if (remote == null ||
          local == null ||
          (remote - local).abs() > 0.000001) {
        return false;
      }
    }
    for (final key in ['inspectedAt', 'locationCapturedAt']) {
      final remote = DateTime.tryParse(server[key] as String? ?? '');
      final local = DateTime.tryParse(row.payload[key] as String? ?? '');
      if (remote == null ||
          local == null ||
          (remote.millisecondsSinceEpoch - local.millisecondsSinceEpoch).abs() >
              1) {
        return false;
      }
    }
    if (row.photoChecksums.isNotEmpty) {
      final remote =
          (server['attachments'] as List? ?? [])
              .map((a) => (a as Map)['checksum'].toString())
              .toList()
            ..sort();
      final local = [...row.photoChecksums]..sort();
      if (!listEquals(remote, local)) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    unawaited(_connectivity?.cancel());
    records = [];
    super.dispose();
  }
}
