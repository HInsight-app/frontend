import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hinsight/src/features/decisions/data/remote/dio_decision_remote_data_source.dart';
import 'package:hinsight/src/features/decisions/data/remote/fake_decision_remote_data_source.dart';
import 'package:hinsight/src/features/decisions/decisions_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Object serverFor(String env) {
    dotenv.loadFromString(envString: 'BASE_URL=http://localhost:8080\n$env');
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container.read(decisionRemoteDataSourceProvider);
  }

  test('decisions go to the real backend unless .env asks for the fake one', () {
    expect(serverFor(''), isA<DioDecisionRemoteDataSource>());
    expect(serverFor('DECISION_API='), isA<DioDecisionRemoteDataSource>());
    expect(serverFor('DECISION_API=live'), isA<DioDecisionRemoteDataSource>());
    expect(serverFor('DECISION_API=fake'), isA<FakeDecisionRemoteDataSource>());
  });
}
