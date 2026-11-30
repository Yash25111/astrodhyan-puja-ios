import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/storage/local_storage.dart';
import '../../../presentation/bloc/auth/auth_bloc.dart';
import '../../../presentation/bloc/profile/profile_bloc.dart';
import '../consultation_debug.dart';
import '../data/consultation_signaling.dart';

/// Starts registration as soon as the startup auth check or login succeeds.
class ConsultationConnection extends StatefulWidget {
  const ConsultationConnection({super.key, required this.child});

  final Widget child;

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  State<ConsultationConnection> createState() => _ConsultationConnectionState();
}

class _ConsultationConnectionState extends State<ConsultationConnection>
    with WidgetsBindingObserver {
  late final ConsultationSocket _socket;
  int _authRevision = 0;

  @override
  void initState() {
    super.initState();
    _socket = context.read<ConsultationSocket>();
    WidgetsBinding.instance.addObserver(this);
    _applyAuthStatus(context.read<AuthBloc>().state.status);
  }

  void _applyAuthStatus(AuthStatus status) {
    final revision = ++_authRevision;
    consultationDebug('App', 'Authentication status=${status.name}');
    if (status == AuthStatus.authenticated) {
      unawaited(_register(revision));
    } else {
      _socket.setUser(null);
    }
  }

  Future<void> _register(int revision) async {
    try {
      final userId = (await context.read<LocalStorage>().getString(
        LocalStorage.userId,
      ))?.trim();
      if (!mounted || revision != _authRevision) return;
      if (userId == null || userId.isEmpty) {
        consultationDebug('App', 'Registration waiting for a stored user ID');
        return;
      }
      _socket.setUser(userId);
    } catch (error) {
      consultationDebug(
        'App',
        'Could not read user ID type=${error.runtimeType}',
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    consultationDebug('App', 'Resumed');
    final status = context.read<AuthBloc>().state.status;
    _applyAuthStatus(status);
    if (status == AuthStatus.authenticated) _socket.resume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiBlocListener(
    listeners: [
      BlocListener<AuthBloc, AuthState>(
        listenWhen: (previous, next) => previous.status != next.status,
        listener: (_, state) => _applyAuthStatus(state.status),
      ),
      // Older sessions may only get a user ID after fetching their profile.
      BlocListener<ProfileBloc, ProfileState>(
        listenWhen: (previous, next) =>
            previous.profile?.id != next.profile?.id &&
            next.profile?.id.isNotEmpty == true,
        listener: (context, _) {
          if (context.read<AuthBloc>().state.status ==
              AuthStatus.authenticated) {
            unawaited(_register(++_authRevision));
          }
        },
      ),
    ],
    child: widget.child,
  );
}
