import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/data/repositories/auth_repository.dart';
import 'package:puja_experts/data/repositories/profile_repository.dart';
import 'package:puja_experts/features/expert_consultation/data/consultation_signaling.dart';
import 'package:puja_experts/features/expert_consultation/presentation/consultation_connection.dart';
import 'package:puja_experts/presentation/bloc/auth/auth_bloc.dart';
import 'package:puja_experts/presentation/bloc/profile/profile_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'opens consultation socket on restored login and closes on logout',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        LocalStorage.userId: 'saved-user',
        LocalStorage.accessToken: 'test-token',
      });
      final storage = LocalStorage();
      final http = HttpService(storage: storage);
      final socket = _RecordingSocket();
      final auth = AuthBloc(AuthRepository(http: http, storage: storage))
        ..add(const AuthStarted());
      final profile = ProfileBloc(
        ProfileRepository(http: http, storage: storage),
      );
      addTearDown(http.dispose);
      addTearDown(auth.close);
      addTearDown(profile.close);
      addTearDown(socket.close);

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<LocalStorage>.value(value: storage),
            RepositoryProvider<ConsultationSocket>.value(value: socket),
          ],
          child: MultiBlocProvider(
            providers: [
              BlocProvider.value(value: auth),
              BlocProvider.value(value: profile),
            ],
            child: const ConsultationConnection(child: SizedBox.shrink()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(socket.users.whereType<String>(), ['saved-user']);

      auth.add(const LogoutRequested());
      await tester.pumpAndSettle();
      expect(socket.users.last, isNull);
    },
  );
}

class _RecordingSocket extends ConsultationSocket {
  _RecordingSocket() : super(url: 'https://example.com');

  final users = <String?>[];

  @override
  void setUser(String? userId) => users.add(userId);
}
