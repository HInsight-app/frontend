import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/dio_provider.dart';
import '../../core/storage/token_storage.dart';
import '../auth/presentation/controllers/auth_controller.dart';
import 'data/local/decision_local_data_source.dart';
import 'data/local/pull_cursor_store.dart';
import 'data/remote/decision_remote_data_source.dart';
import 'data/remote/dio_decision_remote_data_source.dart';
import 'data/remote/fake_decision_remote_data_source.dart';
import 'data/repositories/decision_repository_impl.dart';
import 'data/repositories/sync_repository_impl.dart';
import 'domain/repositories/decision_repository.dart';

/// The on-device store. Opened once in main() (it's async) and supplied with
/// `overrideWithValue`; tests supply their own.
final decisionLocalDataSourceProvider = Provider<DecisionLocalDataSource>(
  (ref) => throw UnimplementedError(
    'decisionLocalDataSourceProvider must be overridden (see main.dart).',
  ),
);

/// Whether decisions go to the real backend. They do unless .env says
/// DECISION_API=fake, except in a browser: the backend has no CORS, so the web
/// preview uses the fake server unless .env says DECISION_API=live.
bool useLiveDecisionApi() {
  final choice = dotenv.env['DECISION_API']?.trim().toLowerCase();
  return kIsWeb ? choice == 'live' : choice != 'fake';
}

/// The real backend through the shared Dio, or the in-memory fake server.
final decisionRemoteDataSourceProvider = Provider<DecisionRemoteDataSource>(
  (ref) => useLiveDecisionApi()
      ? DioDecisionRemoteDataSource(ref.watch(dioProvider))
      : FakeDecisionRemoteDataSource(),
);

/// Used only in the web preview, where login is skipped.
const previewUserId = 'web-preview-user';

/// The signed-in student's id, whose records the app shows and syncs.
final currentUserIdProvider = Provider<String>(
  (ref) => ref.watch(authControllerProvider).valueOrNull?.id ?? previewUserId,
);

/// Where each user's next pull starts, kept in the device's secure storage.
final pullCursorStoreProvider = Provider<PullCursorStore>(
  (ref) => PullCursorStore(ref.watch(secureStorageProvider)),
);

/// Sends the changes saved on the device to the server and brings back the
/// server's (paper III-F).
final syncRepositoryProvider = Provider<SyncRepositoryImpl>(
  (ref) => SyncRepositoryImpl(
    local: ref.watch(decisionLocalDataSourceProvider),
    remote: ref.watch(decisionRemoteDataSourceProvider),
    userId: ref.watch(currentUserIdProvider),
    cursors: ref.watch(pullCursorStoreProvider),
  ),
);

final decisionRepositoryProvider = Provider<DecisionRepository>(
  (ref) => DecisionRepositoryImpl(
    local: ref.watch(decisionLocalDataSourceProvider),
    remote: ref.watch(decisionRemoteDataSourceProvider),
    sync: ref.watch(syncRepositoryProvider),
    userId: ref.watch(currentUserIdProvider),
  ),
);
