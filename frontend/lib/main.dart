import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart' show GoogleSignInException;
import 'package:flutter/services.dart';

import 'screens/adaptive_screen.dart';
import 'screens/home_tab.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'models/child_record.dart';
import 'models/user_role.dart';
import 'screens/privacy_policy_screen.dart';
import 'screens/create_account_screen.dart';
import 'screens/children_screen.dart';
import 'screens/progress_screen.dart';
import 'screens/google_profile_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/splash_screen.dart';
import 'services/api_client.dart';
import 'services/auth_api_service.dart';
import 'services/google_identity.dart';
import 'widgets/ink_card.dart';
import 'widgets/mascot.dart';
import 'widgets/poster.dart';

void main() {
  runApp(const MyApp());
}

/// Root application widget configuring themes and initial routes.
/// Returns to the sign-in screen whenever the backend rejects the session.
class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    AuthSession.instance.addListener(_onSessionChanged);
  }

  @override
  void dispose() {
    AuthSession.instance.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    if (!AuthSession.instance.expired) return;
    childrenStore.clear();
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    _messengerKey.currentState?.showSnackBar(
      const SnackBar(
        content: Text('Your session has expired. Please sign in again.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      title: 'INTELLISCREEN',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const SplashScreen(next: WelcomeLoginScreen()),
    );
  }
}

/// Main welcome and login screen for INTELLISCREEN.
/// Designed to be responsive across web (Chrome) and mobile devices.
class WelcomeLoginScreen extends StatefulWidget {
  const WelcomeLoginScreen({super.key});

  @override
  State<WelcomeLoginScreen> createState() => _WelcomeLoginScreenState();
}

class _WelcomeLoginScreenState extends State<WelcomeLoginScreen> {
  // Form key for simple field validation.
  final _formKey = GlobalKey<FormState>();

  // Text editing controllers for user inputs.
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isPasswordVisible = false;
  bool _isAuthenticating = false;
  final AuthApiService _authService = AuthApiService();

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  /// Opens the dashboard straight away when this device is still signed in.
  /// Runs in the background, so it never blocks signing in by hand.
  Future<void> _restoreSession() async {
    final user = await _authService.restoreSession();
    if (user == null || !mounted || _dashboardOpen || _isAuthenticating) return;
    await _openDashboard(user);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Signs in against the backend before opening the dashboard.
  Future<void> _handleLogin() => _authenticate(
    () => _authService.login(
      email: _emailController.text.trim(),
      password: _passwordController.text,
    ),
  );

  /// Opens the Create Account page; a new account is signed in straight away.
  Future<void> _openCreateAccount() async {
    final user = await Navigator.of(context).push<AuthUser>(
      MaterialPageRoute(builder: (context) => const CreateAccountScreen()),
    );
    if (user != null && mounted) await _openDashboard(user);
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isAuthenticating) return;
    setState(() => _isAuthenticating = true);

    AuthUser? user;
    try {
      final token = await GoogleIdentity.shared.idToken();
      if (token == null) return;
      final result = await _authService.signInWithGoogle(idToken: token);
      user = result.user;
      if (user != null && mounted) {
        // Says why no sign-up questions were asked.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${user.email} already has an account '
              '(${UserRole.fromApi(user.role).label}). You are signed in.',
            ),
          ),
        );
      }
      if (user == null && mounted) {
        user = await Navigator.of(context).push<AuthUser>(
          MaterialPageRoute(
            builder: (context) => GoogleProfileScreen(
              idToken: token,
              email: result.email,
              fullName: result.fullName,
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        final message = error is ApiException
            ? error.message
            : error is GoogleSignInException
            ? 'Google sign-in failed (${error.code.name}). '
                  '${error.description ?? ''}'
            : 'Google sign-in failed. Please try again.';
        debugPrint('Google sign-in failed: $error');
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
      return;
    } finally {
      if (mounted) setState(() => _isAuthenticating = false);
    }

    if (user != null && mounted) await _openDashboard(user);
  }

  Future<void> _authenticate(Future<AuthUser> Function() request) async {
    if (_isAuthenticating) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isAuthenticating = true);

    final AuthUser user;
    try {
      user = await request();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
      return;
    } finally {
      if (mounted) setState(() => _isAuthenticating = false);
    }

    if (!mounted) return;
    await _openDashboard(user);
  }

  bool _dashboardOpen = false;

  Future<void> _openDashboard(AuthUser user) async {
    _passwordController.clear();
    _dashboardOpen = true;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => DashboardScreen(
          role: UserRole.fromApi(user.role),
          email: user.email,
          fullName: user.fullName,
        ),
      ),
    );

    // However the dashboard was closed, the session ends with it.
    _dashboardOpen = false;
    _authService.logout();
    childrenStore.clear();
  }

  @override
  Widget build(BuildContext context) {
    // Responsive layout wrapper
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.primary,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                // Max width constraint ensures optimal appearance on web/desktop (Chrome)
                constraints: const BoxConstraints(maxWidth: 460),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      // The name sits on the headline like a sticker.
                      const Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(bottom: 46),
                            child: PosterHeadline([
                              'Screen early.',
                            ], punchline: 'Support early.'),
                          ),
                          Wordmark(fontSize: 34, badge: true),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Academic Screening & Progress Monitoring',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.surfaceWhite,
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Peeks over the top edge of the card.
                      const Align(
                        heightFactor: 0.72,
                        alignment: Alignment.topCenter,
                        child: Mascot(size: 130),
                      ),
                      InkCard(
                        color: AppColors.cream,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 26,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Email Input Field
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              decoration: InputDecoration(
                                labelText: 'Email Address',
                                hintText: 'name@example.com',
                                prefixIcon: const Icon(
                                  Icons.mail_outline_rounded,
                                  size: 20,
                                ),
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Please enter your email';
                                }
                                if (!value.contains('@') ||
                                    !value.contains('.')) {
                                  return 'Please enter a valid email';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),

                            // Password Input Field with Show/Hide Control
                            TextFormField(
                              controller: _passwordController,
                              obscureText: !_isPasswordVisible,
                              decoration: InputDecoration(
                                labelText: 'Password',
                                hintText: 'Enter your password',
                                prefixIcon: const Icon(
                                  Icons.lock_outline_rounded,
                                  size: 20,
                                ),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _isPasswordVisible
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    size: 20,
                                    color: AppColors.textMuted,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _isPasswordVisible = !_isPasswordVisible;
                                    });
                                  },
                                  tooltip: _isPasswordVisible
                                      ? 'Hide password'
                                      : 'Show password',
                                ),
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Please enter your password';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 24),

                            // Login Button
                            ElevatedButton(
                              onPressed: _isAuthenticating
                                  ? null
                                  : _handleLogin,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Text('Sign In'),
                                  const SizedBox(width: 8),
                                  const Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            if (GoogleIdentity.shared.isAvailable) ...[
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(52),
                                ),
                                onPressed: _isAuthenticating
                                    ? null
                                    : _handleGoogleSignIn,
                                icon: const Icon(
                                  Icons.account_circle_outlined,
                                  size: 18,
                                ),
                                label: const Text('Sign in with Google'),
                              ),
                              const SizedBox(height: 12),
                            ],

                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                              ),
                              onPressed: _isAuthenticating
                                  ? null
                                  : _openCreateAccount,
                              icon: const Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 18,
                              ),
                              label: const Text('New here? Create an account'),
                            ),
                            const Divider(height: 28, color: AppColors.border),

                            // Child-Friendly & Supportive Footer Note
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.spa_outlined,
                                  size: 16,
                                  color: AppColors.primaryBtn,
                                ),
                                SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Supporting early dyslexia & dysgraphia screening',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.textMuted,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// STAGE 2: DASHBOARD IMPLEMENTATION
// ============================================================================

/// Dashboard screen displaying academic screening overview and quick access
/// to learner profiles, screening sessions, results, and progress monitoring.
class DashboardScreen extends StatefulWidget {
  final UserRole role;
  final String email;
  final String? fullName;

  const DashboardScreen({
    super.key,
    required this.role,
    required this.email,
    this.fullName,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  UserRole get role => widget.role;
  String get email => widget.email;

  @override
  void initState() {
    super.initState();
    childrenStore.load();
  }

  /// Selected tab of the bottom bar: Home (Children for an assessor),
  /// Adaptive, Progress, Profile.
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final isAssessor = role == UserRole.assessor;
    // The session has the newest name, after it was edited on Profile.
    final String greetingName =
        AuthSession.instance.user?.fullName ?? widget.fullName ?? role.label;

    // The system back button returns to Home, then leaves the app without
    // signing out, so the session stays; Sign Out signs out.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_tab != 0) {
          setState(() => _tab = 0);
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        // Matches the open tab, which shows behind the bottom bar's corners.
        backgroundColor: switch (_tab) {
          1 => AppColors.cream,
          2 => AppColors.pageLilac,
          _ => AppColors.surfaceSoft,
        },
        // A parent's Home brings its own top.
        appBar: _tab != 0 || !isAssessor
            ? null
            : AppBar(
                automaticallyImplyLeading: false,
                titleSpacing: 16,
                title: Row(
                  children: [
                    const Mascot(size: 46),
                    const SizedBox(width: 10),
                    // Shrinks instead of overflowing on narrow phones.
                    const Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wordmark(
                              fontSize: 20,
                              color: AppColors.navy,
                              rays: AppColors.mascot,
                            ),
                            Text(
                              'Screening Dashboard',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                actions: [
                  IconButton(
                    tooltip: 'Privacy policy',
                    icon: const Icon(
                      Icons.privacy_tip_outlined,
                      size: 20,
                      color: AppColors.textMuted,
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PrivacyPolicyScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
        bottomNavigationBar: _BottomBar(
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (tab) => setState(() => _tab = tab),
            height: 68,
            elevation: 0,
            backgroundColor: AppColors.navy,
            indicatorColor: AppColors.primaryBtn,
            destinations: [
              if (isAssessor)
                const NavigationDestination(
                  icon: Icon(Icons.people_alt_outlined),
                  selectedIcon: Icon(Icons.people_alt_rounded),
                  label: 'Children',
                )
              else
                const NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
              NavigationDestination(
                icon: ListenableBuilder(
                  listenable: childrenStore,
                  builder: (context, icon) => Badge.count(
                    count: childrenStore.newAdaptiveTests,
                    isLabelVisible: childrenStore.newAdaptiveTests > 0,
                    child: icon,
                  ),
                  child: const Icon(Icons.extension_rounded),
                ),
                label: 'Adaptive',
              ),
              const NavigationDestination(
                icon: Icon(Icons.bar_chart_rounded),
                label: 'Progress',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profile',
              ),
            ],
          ),
        ),
        body: IndexedStack(
          index: _tab,
          children: [
            // Only the open tab moves, so its mascot waves when it is opened.
            for (final (i, tab) in [
              if (isAssessor)
                const ChildrenScreen()
              else
                HomeTab(name: greetingName),
              const AdaptiveScreen(),
              if (isAssessor)
                const ChildrenScreen(forProgress: true)
              else
                const ProgressScreen(),
              ProfileScreen(
                name: greetingName,
                email: email,
                role: role,
                onEdited: () => setState(() {}),
                onSignOut: () => Navigator.of(context).pop(),
              ),
            ].indexed)
              TickerMode(enabled: i == _tab, child: tab),
          ],
        ),
      ),
    );
  }
}

/// The bottom bar: a rounded black card with white labels and the selected tab
/// filled.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    bool selected(Set<WidgetState> states) =>
        states.contains(WidgetState.selected);
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(12, 4, 14, 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.navy,
          borderRadius: BorderRadius.circular(28),
          border: AppShapes.inkBorder,
          boxShadow: AppShapes.flatShadow,
        ),
        child: Padding(
          // Leaves the outline visible.
          padding: const EdgeInsets.all(AppShapes.line),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: NavigationBarTheme(
                data: NavigationBarThemeData(
                  iconTheme: const WidgetStatePropertyAll(
                    IconThemeData(size: 22, color: AppColors.surfaceWhite),
                  ),
                  labelTextStyle: WidgetStateProperty.resolveWith(
                    (states) => TextStyle(
                      fontFamily: AppFonts.main,
                      fontSize: 13,
                      letterSpacing: 0.2,
                      fontWeight: selected(states)
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: AppColors.surfaceWhite,
                    ),
                  ),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
