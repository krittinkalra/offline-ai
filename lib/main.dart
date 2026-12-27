import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:llm_cpp_chat_app/features/chat/presentation/pages/chat_page.dart';
import 'package:llm_cpp_chat_app/features/download_manager/presentation/bloc/download_manager_bloc.dart';
import 'package:llm_cpp_chat_app/features/download_manager/presentation/bloc/models_bloc.dart';
import 'package:llm_cpp_chat_app/features/settings/presentation/bloc/settings_event.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/di/injection_container.dart' as di;
import 'core/theme/app_theme.dart';
import 'features/chat/presentation/bloc/chat_bloc.dart';
import 'features/model_picker/presentation/bloc/model_picker_bloc.dart';
import 'features/model_picker/presentation/bloc/model_picker_event.dart';
import 'features/multi_device/data/share_service.dart';
import 'features/settings/data/services/support_service.dart';
import 'features/settings/presentation/bloc/settings_bloc.dart';
import 'features/onboarding/presentation/pages/onboarding_page.dart';
import 'features/chat/domain/services/local_model_service_interface.dart';

void main() async {
  // Ensure Flutter is initialized
  WidgetsFlutterBinding.ensureInitialized();

  // Enhanced error handling for Flutter framework errors
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('═══════════════════════════════════════════════════════════');
    debugPrint('Flutter Error: ${details.exception}');
    debugPrint('Library: ${details.library}');
    debugPrint('Stack: ${details.stack}');
    debugPrint('═══════════════════════════════════════════════════════════');
  };

  // Handle async errors that occur outside of Flutter's error handling
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('═══════════════════════════════════════════════════════════');
    debugPrint('Async Error: $error');
    debugPrint('Stack: $stack');
    debugPrint('═══════════════════════════════════════════════════════════');
    return true; // Return true to indicate error was handled
  };

  // Custom error widget builder to prevent black screens
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      child: Container(
        color: Colors.white,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 64,
                  color: Colors.red,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Something went wrong',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Please restart the app.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  };

  // Initialize dependency injection
  try {
    await di.init();
    // Listens for store transactions from launch, so none are left unfinished.
    di.sl<SupportService>();
  } catch (e, stackTrace) {
    debugPrint('Error initializing dependencies: $e');
    debugPrint('Stack trace: $stackTrace');
  }

  await ShareService.loadDeviceName();
  runApp(const MainApp());
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  AppLifecycleListener? _appLifecycleListener;

  @override
  void initState() {
    super.initState();
    _appLifecycleListener = AppLifecycleListener(
      onExitRequested: () async {
        _shutdownLocalModelService();
        return AppExitResponse.exit;
      },
      onDetach: _shutdownLocalModelService,
    );
  }

  void _shutdownLocalModelService() {
    if (di.sl.isRegistered<LocalModelServiceInterface>()) {
      di.sl<LocalModelServiceInterface>().dispose();
    }
  }

  @override
  void dispose() {
    _shutdownLocalModelService();
    _appLifecycleListener?.dispose();
    super.dispose();
  }

  Future<bool> _isOnboardingComplete() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('onboarding_complete') ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => di.sl<ChatBloc>()),
        BlocProvider<DownloadManagerBloc>(
          create: (_) => di.sl<DownloadManagerBloc>(),
        ),
        BlocProvider<ModelsBloc>(create: (_) => di.sl<ModelsBloc>()),
        BlocProvider(
          create: (context) => di.sl<SettingsBloc>()..add(GetSettingsEvent()),
        ),
        BlocProvider(
          create: (context) {
            final bloc = di.sl<ModelPickerBloc>();
            // Fetch model path at startup
            bloc.add(GetModelPathEvent());
            return bloc;
          },
        ),
      ],
      child: FutureBuilder<bool>(
        future: _isOnboardingComplete(),
        builder: (context, snapshot) {
          debugPrint('FutureBuilder state: ${snapshot.connectionState}, hasData: ${snapshot.hasData}, hasError: ${snapshot.hasError}');
          
          if (snapshot.connectionState == ConnectionState.waiting) {
            debugPrint('Showing loading indicator');
            return MaterialApp(
              title: 'Offline AI : Private, Local GPT',
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              debugShowCheckedModeBanner: false,
              themeMode: ThemeMode.light, // Force light mode for debugging
              home: const Scaffold(
                backgroundColor: Colors.white,
                body: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Loading...', style: TextStyle(color: Colors.black)),
                    ],
                  ),
                ),
              ),
            );
          }
          
          if (snapshot.hasError) {
            debugPrint('Error checking onboarding: ${snapshot.error}');
            debugPrint('Stack trace: ${snapshot.stackTrace}');
            // Show onboarding page on error
            return MaterialApp(
              title: 'Offline AI : Private, Local GPT',
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              debugShowCheckedModeBanner: false,
              themeMode: ThemeMode.light, // Force light mode for debugging
              home: const OnboardingPage(),
            );
          }
          
          final onboardingComplete = snapshot.data ?? false;
          debugPrint('Onboarding complete: $onboardingComplete');
          debugPrint('Showing ${onboardingComplete ? "ChatPage" : "OnboardingPage"}');
          
          return MaterialApp(
            title: 'OfflineAI',
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            debugShowCheckedModeBanner: false,
            themeMode: ThemeMode.light, // Force light mode for debugging
            home:
                onboardingComplete ? const ChatPage() : const OnboardingPage(),
          );
        },
      ),
    );
  }
}
