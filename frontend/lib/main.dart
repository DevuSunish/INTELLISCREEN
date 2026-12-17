import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart' show GoogleSignInException;
import 'package:flutter/services.dart';

import 'screens/home_tab.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'models/child_record.dart';
import 'models/user_role.dart';
import 'screens/children_screen.dart';
import 'screens/privacy_policy_screen.dart';
import 'screens/create_account_screen.dart';
import 'screens/assessments_screen.dart';
import 'screens/google_profile_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/splash_screen.dart';
import 'services/api_client.dart';
import 'services/auth_api_service.dart';
import 'services/google_identity.dart';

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
    // Soft teal & serene blue palette for a calm, professional, child-friendly look. // Serene teal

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
    return Scaffold(
      body: Container(
        // Subtle gradient background: soft teal to gentle sky blue
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.surfaceSky, // Soft mint / teal
              AppColors.bgPage, // Soft sky blue
              AppColors.surfaceWhite, // Crisp white
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                // Max width constraint ensures optimal appearance on web/desktop (Chrome)
                constraints: const BoxConstraints(maxWidth: 460),
                child: Form(
                  key: _formKey,
                  child: Card(
                    color: AppColors.surfaceWhite,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 32,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // App Icon / Logo Badge
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceSky,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.surfaceSky,
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.auto_stories_rounded,
                              size: 34,
                              color: AppColors.primaryBtn,
                            ),
                          ),
                          const SizedBox(height: 16),

                          // App Title
                          const Text(
                            'INTELLISCREEN',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.5,
                              color: AppColors.textHeading,
                            ),
                          ),
                          const SizedBox(height: 6),

                          // Subtitle
                          const Text(
                            'Academic Screening & Progress Monitoring',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 28),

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
                            onPressed: _isAuthenticating ? null : _handleLogin,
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
                                minimumSize: const Size.fromHeight(46),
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
                              minimumSize: const Size.fromHeight(46),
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

  /// Selected tab of the bottom bar: Home, Children, Results, Progress, Profile.
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    const Color primaryTeal = AppColors.primaryBtn;
    final String roleTitle = role.title;
    final String greetingName = widget.fullName ?? role.label;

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
        backgroundColor: AppColors.surfaceSoft,
        appBar: _tab != 0
            ? null
            : AppBar(
                automaticallyImplyLeading: false,
                titleSpacing: 16,
                title: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSky,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.auto_stories_rounded,
                        size: 20,
                        color: primaryTeal,
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Shrinks instead of overflowing on narrow phones.
                    const Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'INTELLISCREEN',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                                color: AppColors.textHeading,
                              ),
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
            backgroundColor: AppColors.surfaceWhite,
            indicatorColor: AppColors.primaryBtn,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.people_alt_outlined),
                selectedIcon: Icon(Icons.people_alt_rounded),
                label: 'Children',
              ),
              NavigationDestination(
                icon: Icon(Icons.fact_check_outlined),
                selectedIcon: Icon(Icons.fact_check_rounded),
                label: 'Tests',
              ),
              NavigationDestination(
                icon: Icon(Icons.timeline_rounded),
                label: 'Progress',
              ),
              NavigationDestination(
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
            HomeTab(
              name: greetingName,
              email: email,
              roleTitle: roleTitle,
              onNewAssessment: () => setState(() => _tab = 2),
            ),
            ChildrenScreen(
              showBack: false,
              isAssessor: role == UserRole.assessor,
            ),
            const AssessmentsScreen(),
            _progressPreview,
            ProfileScreen(
              name: widget.fullName ?? role.label,
              email: email,
              role: role,
              onSignOut: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// STAGE 2: PLACEHOLDER SCREEN FOR FUTURE MODULES
// ============================================================================

/// Clean placeholder screen displaying a feature preview for modules under development.
/// Clearly communicates demo status and offers simple navigation back to the dashboard.
class FeaturePlaceholderScreen extends StatelessWidget {
  final String featureTitle;
  final IconData featureIcon;
  final Color accentColor;
  final String description;
  final List<String> upcomingHighlights;

  const FeaturePlaceholderScreen({
    super.key,
    required this.featureTitle,
    required this.featureIcon,
    required this.accentColor,
    required this.description,
    required this.upcomingHighlights,
    this.showBack = true,
  });

  /// False when shown as a tab of the bottom bar.
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceSoft,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: !showBack
            ? null
            : IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.textHeading,
                ),
                tooltip: 'Return to Dashboard',
                onPressed: () => Navigator.of(context).pop(),
              ),
        title: Text(
          featureTitle,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textHeading,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Card(
                color: AppColors.surfaceWhite,
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Icon badge
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(featureIcon, size: 32, color: accentColor),
                      ),
                      const SizedBox(height: 16),

                      // Title
                      Text(
                        featureTitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textHeading,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Status pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.bgPage,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.construction_rounded,
                              size: 13,
                              color: AppColors.primaryBtn,
                            ),
                            SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Feature in Development',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primaryBtn,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Description
                      Text(
                        description,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Planned Features Box
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSoft,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: const [
                            BoxShadow(
                              color: AppColors.shadow,
                              blurRadius: 24,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Planned Capabilities:',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textHeading,
                              ),
                            ),
                            const SizedBox(height: 10),
                            ...upcomingHighlights.map(
                              (highlight) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      size: 16,
                                      color: AppColors.primaryBtn,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        highlight,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          height: 1.4,
                                          color: AppColors.textHeading,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (showBack) ...[
                        const SizedBox(height: 24),

                        // Return to Dashboard Button
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primaryBtn,
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.arrow_back_rounded, size: 18),
                          label: const Text('Return to Dashboard'),
                        ),
                      ],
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

const _progressPreview = FeaturePlaceholderScreen(
  showBack: false,
  featureTitle: 'Progress Tracking',
  featureIcon: Icons.timeline_rounded,
  accentColor: AppColors.primaryBtn,
  description: 'The Progress Tracking module provides longitudinal progress monitoring to evaluate how a child responds to targeted reading and writing interventions over time.',
  upcomingHighlights: [
    'Periodic benchmark comparison charts (beginning, middle, and end of year)',
    'Intervention response tracking across specific phonics and motor goals',
    'Visual progress milestones designed to celebrate student growth',
    'Collaborative notes between home and classroom teachers',
  ],
);

/// The bottom bar as a rounded floating card, with the selected tab filled.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    bool selected(Set<WidgetState> states) =>
        states.contains(WidgetState.selected);
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surfaceWhite,
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26221D72),
              blurRadius: 20,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: NavigationBarTheme(
              data: NavigationBarThemeData(
                iconTheme: WidgetStateProperty.resolveWith(
                  (states) => IconThemeData(
                    size: 22,
                    color: selected(states)
                        ? AppColors.surfaceWhite
                        : AppColors.textMuted,
                  ),
                ),
                labelTextStyle: WidgetStateProperty.resolveWith(
                  (states) => TextStyle(
                    fontFamily: AppFonts.main,
                    fontSize: 13,
                    letterSpacing: 0.2,
                    fontWeight: selected(states)
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: selected(states)
                        ? AppColors.primaryBtn
                        : AppColors.textMuted,
                  ),
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
