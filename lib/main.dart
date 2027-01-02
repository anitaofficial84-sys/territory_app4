import 'ui_kit.dart';
import 'strength_screen.dart';
import 'exercise_guide_screen.dart';
import 'activity_store.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'firebase_options.dart';
import 'territory_engine.dart';
import 'insights_screen.dart';
import 'app_flags.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'activity_model.dart';
import 'gps_smoother.dart';
import 'gps_engine.dart';
import 'hex_grid.dart';
import 'home_screen.dart';
import 'activity_history_screen.dart';
import 'phase2_runtime.dart';
import 'account_deletion.dart';
import 'activity_replay.dart';
import 'cloud_sync.dart';
import 'background_guard.dart';
import 'recording_draft.dart';
import 'legacy_game_preferences.dart';
import 'training_profile_screen.dart';

const _cellsKey='territory_hex_cells', _activitiesKey='territory_activities_v2', _coinsKey='territory_coins', _xpKey='territory_king_xp', _carryKey='territory_coin_carry_m';
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
  runApp(const TerritoryApp());
}
class TerritoryApp extends StatelessWidget{const TerritoryApp({super.key});@override Widget build(BuildContext c)=>MaterialApp(title:'TERRITORY',debugShowCheckedModeBanner:false,theme:buildSoftTheme(),home:const AuthGate());}
ThemeData _dark()=>ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:const Color(0xFF090D12),colorScheme:const ColorScheme.dark(primary:Color(0xFFB8F36B),secondary:Color(0xFF72D6C5),surface:Color(0xFF121922)),useMaterial3:true);

Future<void>? _googleInitFuture;
Future<void> _ensureGoogleInit() {
  return _googleInitFuture ??= GoogleSignIn.instance
      .initialize(
        serverClientId: '309474298503-j2hhjei25m2e2774chl8u1277bkjmi7v.apps.googleusercontent.com',
      )
      .catchError((Object error) {
    _googleInitFuture = null;
    throw error;
  });
}

Future<void> _syncAfterLogin() async {
  try {
    await CloudSync.sync().timeout(const Duration(seconds: 8), onTimeout: () {});
  } catch (_) {}
}

Future<void> _signOutEverywhere() async {
  try {
    await CloudSync.sync().timeout(const Duration(seconds: 4), onTimeout: () {});
  } catch (_) {}
  try {
    await _ensureGoogleInit();
    await GoogleSignIn.instance.signOut();
  } catch (_) {}
  await FirebaseAuth.instance.signOut();
  try {
    final prefs = await SharedPreferences.getInstance();
    await clearLegacyGameWorldPreferences(prefs);
  } catch (_) {}
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Future<User?> _initialUser;
  @override void initState() {
    super.initState();
    _initialUser = FirebaseAuth.instance.authStateChanges().first;
    unawaited(_backgroundSync());
  }
  Future<void> _backgroundSync() async {
    try {
      final u = await _initialUser;
      if (u != null) await CloudSync.sync();
    } catch (_) {}
  }
  @override Widget build(BuildContext context) => FutureBuilder<User?>(
    future: _initialUser,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }
      return snapshot.data == null ? const LoginScreen() : const RootShell();
    },
  );
}

class LoginScreen extends StatefulWidget{const LoginScreen({super.key});@override State<LoginScreen> createState()=>_LoginScreenState();}
class _LoginScreenState extends State<LoginScreen> {
  bool _obscure = true;
  bool _busy = false;
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email aur password enter karo')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      await _syncAfterLogin();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const RootShell()),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final message = switch (e.code) {
        'user-not-found' || 'wrong-password' || 'invalid-credential' => 'Email ya password galat hai.',
        'invalid-email' => 'Email address valid nahi hai.',
        'too-many-requests' => 'Bahut attempts hue. Thodi der baad try karo.',
        'network-request-failed' => 'Internet connection check karo.',
        _ => e.message ?? 'Login nahi ho paya. Dobara try karo.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Login nahi ho paya. Dobara try karo.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static Future<void> get _googleSignInInitialization => _ensureGoogleInit();

  Future<void> _googleLogin() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _googleSignInInitialization;
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw StateError('Google sign-in is unavailable on this platform.');
      }
      final googleUser = await GoogleSignIn.instance.authenticate();
      final googleAuth = googleUser.authentication;
      final idToken = googleAuth.idToken;
      if (idToken == null) {
        throw StateError('Google did not return an ID token.');
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      await FirebaseAuth.instance.signInWithCredential(credential);
      await _syncAfterLogin();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const RootShell()),
      );
    } on GoogleSignInException catch (e) {
      if (!mounted) return;
      if (e.code == GoogleSignInExceptionCode.canceled) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Google Sign-In error: ${e.code.name}')),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final message = e.code == 'network-request-failed'
          ? 'Internet connection check karo.'
          : 'Firebase Auth error: ${e.code}';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Google login error: ${e.runtimeType}')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context),
      child: Scaffold(
        backgroundColor: Soft.bg,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFD5DEE5)),
                        ),
                        child: const Icon(
                          Icons.explore_rounded,
                          color: Soft.skyDeep,
                          size: 34,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Welcome back',
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -0.5),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Territory me continue karne ke liye login karo.',
                      style: TextStyle(color: Colors.black54, fontSize: 14),
                    ),
                    const SizedBox(height: 28),
                    _field(_email, 'Email', Icons.mail_outline, TextInputType.emailAddress),
                    const SizedBox(height: 14),
                    _passwordField(),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
                          );
                        },
                        child: const Text('Forgot password?'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton(
                        onPressed: _busy ? null : _login,
                        style: FilledButton.styleFrom(
                          backgroundColor: Soft.orange,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                        ),
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Login', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        const Expanded(child: Divider(color: Color(0xFFD5DEE5))),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text('OR', style: TextStyle(color: Colors.black38, fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                        const Expanded(child: Divider(color: Color(0xFFD5DEE5))),
                      ],
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: OutlinedButton(
                        onPressed: _busy ? null : _googleLogin,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Soft.ink,
                          side: const BorderSide(color: Color(0xFFD5DEE5)),
                          shape: const StadiumBorder(),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.g_mobiledata, size: 25),
                            SizedBox(width: 6),
                            Text('Continue with Google', style: TextStyle(fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    Center(
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          const Text('New to Territory? ', style: TextStyle(color: Colors.black54)),
                          TextButton(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const SignUpScreen()),
                              );
                            },
                            child: const Text('Create account'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Center(
                      child: Text(
                        'Your activity data stays on your device.',
                        style: TextStyle(color: Colors.black38, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController controller, String label, IconData icon, TextInputType type) {
    return TextField(
      controller: controller,
      keyboardType: type,
      style: const TextStyle(color: Soft.ink),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFD5DEE5)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Soft.skyDeep),
        ),
      ),
    );
  }

  Widget _passwordField() {
    return TextField(
      controller: _password,
      obscureText: _obscure,
      style: const TextStyle(color: Soft.ink),
      decoration: InputDecoration(
        labelText: 'Password',
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          onPressed: () => setState(() => _obscure = !_obscure),
          icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
        ),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFD5DEE5)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Soft.skyDeep),
        ),
      ),
    );
  }
}


class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _hidePassword = true;
  bool _hideConfirmPassword = true;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() => _busy = true);
    try {
      final credential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      await credential.user?.updateDisplayName(_name.text.trim());
      await _syncAfterLogin();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const RootShell()),
        (route) => false,
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final message = switch (e.code) {
        'email-already-in-use' => 'Is email par account pehle se bana hua hai.',
        'invalid-email' => 'Email address valid nahi hai.',
        'weak-password' => 'Password aur strong rakho.',
        'operation-not-allowed' => 'Firebase Console me Email/Password sign-in enable karo.',
        _ => e.message ?? 'Account create nahi ho paya.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account create nahi ho paya. Dobara try karo.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _decoration(String label, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Color(0xFFD5DEE5)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Soft.skyDeep),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context),
      child: Scaffold(
        backgroundColor: Soft.bg,
        appBar: AppBar(
          backgroundColor: Soft.bg,
          foregroundColor: Soft.ink,
          title: const Text('Create account'),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.person_add_alt_1_rounded,
                          color: Soft.skyDeep, size: 48),
                      const SizedBox(height: 18),
                      const Text('Join Territory',
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 6),
                      const Text('Apna account banane ke liye details bharo.',
                          style: TextStyle(color: Colors.black54)),
                      const SizedBox(height: 26),
                      TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: _decoration('Full name', Icons.person_outline),
                        validator: (value) => (value == null || value.trim().isEmpty)
                            ? 'Name enter karo'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: _decoration('Email', Icons.mail_outline),
                        validator: (value) {
                          final email = value?.trim() ?? '';
                          return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
                              ? null
                              : 'Valid email enter karo';
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _password,
                        obscureText: _hidePassword,
                        textInputAction: TextInputAction.next,
                        decoration: _decoration(
                          'Password',
                          Icons.lock_outline,
                          suffix: IconButton(
                            onPressed: () => setState(() => _hidePassword = !_hidePassword),
                            icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          ),
                        ),
                        validator: (value) => (value ?? '').length >= 8
                            ? null
                            : 'Password kam se kam 8 characters ka ho',
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _confirmPassword,
                        obscureText: _hideConfirmPassword,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: _decoration(
                          'Confirm password',
                          Icons.lock_reset_outlined,
                          suffix: IconButton(
                            onPressed: () => setState(() => _hideConfirmPassword = !_hideConfirmPassword),
                            icon: Icon(_hideConfirmPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          ),
                        ),
                        validator: (value) => value == _password.text
                            ? null
                            : 'Passwords match nahi karte',
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed: _busy ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: Soft.orange,
                            foregroundColor: Colors.white,
                            shape: const StadiumBorder(),
                          ),
                          child: _busy
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Create account', style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Already have an account? Login'),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Account creation will work after authentication is connected.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black38, fontSize: 11),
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

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: _email.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password reset link email par bhej diya hai.')),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final message = e.code == 'invalid-email'
          ? 'Email address valid nahi hai.'
          : e.code == 'user-not-found'
              ? 'Is email se account nahi mila.'
              : e.message ?? 'Reset email nahi bhej paye.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reset email nahi bhej paye. Dobara try karo.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context),
      child: Scaffold(
        backgroundColor: Soft.bg,
        appBar: AppBar(
          backgroundColor: Soft.bg,
          foregroundColor: Soft.ink,
          title: const Text('Reset password'),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.mark_email_read_outlined,
                          color: Soft.skyDeep, size: 52),
                      const SizedBox(height: 20),
                      const Text('Forgot password?',
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      const Text(
                        'Apne account ka email enter karo. Reset link bhejne ki service authentication setup ke baad chalegi.',
                        style: TextStyle(color: Colors.black54, height: 1.5),
                      ),
                      const SizedBox(height: 26),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Email',
                          prefixIcon: const Icon(Icons.mail_outline),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: const BorderSide(color: Color(0xFFD5DEE5)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: const BorderSide(color: Soft.skyDeep),
                          ),
                        ),
                        validator: (value) {
                          final email = value?.trim() ?? '';
                          return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
                              ? null
                              : 'Valid email enter karo';
                        },
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed: _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: Soft.orange,
                            foregroundColor: Colors.white,
                            shape: const StadiumBorder(),
                          ),
                          child: const Text('Continue',
                              style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Back to login'),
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

class RootShell extends StatefulWidget{const RootShell({super.key});@override State<RootShell> createState()=>_RootShellState();}
class _RootShellState extends State<RootShell>{int _tab=0;final _tracker=GlobalKey<TrackerScreenState>();int _homeVersion=0;int _insightsVersion=0;
 void _record(){setState(()=>_tab=1);WidgetsBinding.instance.addPostFrameCallback((_)=>_tracker.currentState?.startRecording());}
 void _select(int i){if(i==2){_record();return;}setState((){_tab=i;if(i==0)_homeVersion++;if(i==3)_insightsVersion++;});}
 void _openActivity(Activity a)=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>ActivityDetailScreen(activity:a)));
 void _openActivityHistory(List<Activity> activities)=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>ActivityHistoryScreen(activities:activities,onOpen:_openActivity)));
 @override Widget build(BuildContext c)=>Scaffold(body:IndexedStack(index:_tab,children:[HomeScreen(key:ValueKey(_homeVersion),onRecord:_record,onOpenMap:()=>setState(()=>_tab=1),onOpenActivity:_openActivity,onOpenHistory:_openActivityHistory),TrackerScreen(key:_tracker),const SizedBox.shrink(),InsightsScreen(key:ValueKey(_insightsVersion),onRecord:_record),ProfileScreen()]),bottomNavigationBar:PillNavBar(selectedIndex:_tab,onSelected:_select,items:const[PillNavItem(Icons.home_outlined,Icons.home_rounded,'Home'),PillNavItem(Icons.map_outlined,Icons.map_rounded,'Maps'),PillNavItem(Icons.play_arrow_rounded,Icons.play_arrow_rounded,'Record',primary:true),PillNavItem(Icons.insights_outlined,Icons.insights_rounded,'Insights'),PillNavItem(Icons.person_outline,Icons.person_rounded,'You')]));}
class _Soon extends StatelessWidget{const _Soon(this.title,this.icon);final String title;final IconData icon;@override Widget build(BuildContext c)=>Scaffold(body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(icon,size:56,color:Colors.grey),const SizedBox(height:12),Text(title,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800)),const Text('Coming soon',style:TextStyle(color:Colors.grey))])));}

class TrackerScreen extends StatefulWidget{const TrackerScreen({super.key});@override State<TrackerScreen> createState()=>TrackerScreenState();}
class TrackerScreenState extends State<TrackerScreen> with WidgetsBindingObserver{int _tileErrors=0;String _tileError='';final MapController _map=MapController();StreamSubscription<Position>? _gps;int _gpsGeneration=0;DateTime? _lastFixAt;DateTime? _lastDraftAt;Timer? _ticker;DateTime? _lastResubAt;final _route=<ActivityPoint>[];final _claimed=<String>{};final _smoother=GpsSmoother();final _gpsEngine=GpsEngine(config:const GpsEngineConfig(maxAccuracyM:25,minimumMovementM:1.5,maxBridgeGap:Duration(minutes:5)));late final TerritoryEngine _territoryEngine;List<Polygon> _polys=[];LatLng _center=const LatLng(28.4595,77.0266);bool _recording=false,_paused=false,_autoPaused=false,_mapReady=false,_loading=true,_starting=false,_finishing=false;Activity? _pendingActivity;LatLng? _lastRawFix;DateTime? _lastRawTimestamp;bool _resumeGap=false;String _status='Getting location…';double _distanceKm=0,_lastAccuracy=0,_carryM=0,_elevationGain=0,_lastAltitude=0,_maxSpeed=0;int _xp=0;DateTime? _started,_lastTimestamp,_lastMoveAt;int _movingSeconds=0,_rejected=0,_newCells=0;String? _candidate;int _candidateHits=0;
 @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);_territoryEngine=TerritoryEngine();_load();_locate();}
 Future<void> _load()async{final p=await SharedPreferences.getInstance();if(!mounted)return;setState((){_claimed.addAll(p.getStringList(_cellsKey)??[]);_territoryEngine.ownedCells.addAll(_claimed);_carryM=p.getDouble(_carryKey)??0;_xp=p.getInt(_xpKey)??0;_polys=_buildPolys();_loading=false;});unawaited(_offerDraftRecovery());}
 Future<void> _locate()async{if(!await Geolocator.isLocationServiceEnabled()){_set('Location is off');return;}var q=await Geolocator.checkPermission();if(q==LocationPermission.denied)q=await Geolocator.requestPermission();if(q==LocationPermission.deniedForever){_set('Location blocked');await Geolocator.openAppSettings();return;}if(q==LocationPermission.denied){_set('Location permission required');return;}try{final p=await Geolocator.getCurrentPosition(locationSettings:const LocationSettings(accuracy:LocationAccuracy.high));if(!mounted)return;setState((){_center=LatLng(p.latitude,p.longitude);_lastAccuracy=p.accuracy;_status='Ready';});_move(_center,16);if(p.accuracy>500)_set('Approximate location only. Turn on "Use precise location" for Territory in app settings.');}catch(_){_set('Could not get GPS fix');}}
 Future<void> startRecording() async {
    if (_recording || _starting || _finishing) return;
    _starting = true;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) { _set('Location is off'); return; }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.deniedForever) {
        _set('Location blocked. Allow it in app settings.');
        await Geolocator.openAppSettings();
        return;
      }
      if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) {
        _set('Location permission required');
        return;
      }
      if (!mounted) return;
      var weakAcc = _lastAccuracy;
      var noFix = false;
      try {
        final cp = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 4)));
        weakAcc = cp.accuracy;
        _lastAccuracy = cp.accuracy;
      } catch (_) { noFix = true; }
      if (!mounted) return;
      if (noFix || weakAcc > _gpsEngine.maxAccuracyM) {
        final go = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('GPS signal is weak'),
            content: Text(noFix
              ? 'No GPS fix yet. Go outside with a clear view of the sky and wait a few seconds. Distance does not count without a fix.'
              : weakAcc > 500
                ? 'Only approximate location is available. Turn on "Use precise location" for Territory in app settings, then try again.'
                : 'GPS accuracy is about ${weakAcc.round()} m. Distance will not count until it gets better. Go outside with open sky for best results.'),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Wait')),
              FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Start anyway')),
            ],
          ),
        );
        if (go != true || !mounted) return;
      }
      await BackgroundGuard.prepare(context);
      if (!mounted) return;
      setState(() {
        _recording=true; _paused=false; _autoPaused=false; _started=DateTime.now();
        _lastTimestamp=null; _lastMoveAt=DateTime.now(); _lastFixAt=DateTime.now(); _route.clear(); _distanceKm=0;
        _movingSeconds=0; _elevationGain=0; _lastAltitude=0; _maxSpeed=0; _newCells=0;
        _rejected=0; _candidate=null; _candidateHits=0; _lastRawFix=null;
        _lastRawTimestamp=null; _resumeGap=false; _smoother.reset(); _gpsEngine.reset(); _status='Recording activity';
        RecordingDraft.begin(); _lastDraftAt=null; _lastResubAt=null;
      });
      _subscribe();
      _startTicker();
    } catch (_) { _set('Could not start GPS recording'); }
    finally { _starting = false; }
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _maybePersistDraft(force: true);
      return;
    }
    if (!_recording || (_paused && !_autoPaused) || _finishing) return;
    final last = _lastFixAt;
    final stale = _gps == null ||
        last == null ||
        DateTime.now().difference(last) > const Duration(seconds: 30);
    if (!stale) return;
    final old = _gps;
    _gps = null;
     _gpsGeneration++; // Ignore callbacks from the subscription being replaced.
    if (old != null) unawaited(old.cancel());
    _smoother.reset();
    _lastRawFix = null;
    _lastRawTimestamp = null;
    _lastFixAt = DateTime.now();
    _subscribe();
    setState(() => _status = 'GPS reconnected');
  }
  void _subscribe(){
   if(!mounted||!_recording||_finishing||(_paused&&!_autoPaused))return;
   final generation=++_gpsGeneration;
   final LocationSettings s=defaultTargetPlatform==TargetPlatform.android
     ?AndroidSettings(accuracy:LocationAccuracy.best,distanceFilter:1,intervalDuration:const Duration(seconds:1),foregroundNotificationConfig:const ForegroundNotificationConfig(notificationTitle:'TERRITORY',notificationText:'Recording your activity',notificationChannelName:'Activity recording',enableWakeLock:true,setOngoing:true))
     :const LocationSettings(accuracy:LocationAccuracy.best,distanceFilter:1);
   _gps=Geolocator.getPositionStream(locationSettings:s).listen(
     (position){
       if(generation==_gpsGeneration)_onPosition(position);
     },
     onError:(_)=>_handleGpsStreamEnd(generation),
     onDone:()=>_handleGpsStreamEnd(generation),
     cancelOnError:true,
   );
  }
  void _handleGpsStreamEnd(int generation){
   if(!mounted||generation!=_gpsGeneration||!_recording||_finishing||(_paused&&!_autoPaused))return;
   if(mounted)setState(()=>_status='GPS stream interrupted. Reconnecting…');
   _resubscribe();
  }
 void _startTicker(){
  _ticker?.cancel();
  _ticker=Timer.periodic(const Duration(seconds:1),(_){
   if(!mounted||!_recording)return;
   setState((){});
   _watchdog();
  });
 }
 void _stopTicker(){_ticker?.cancel();_ticker=null;}
 /// No fix at all for 20 s while recording: the location stream has stalled, so start it again.
 void _watchdog(){
  if((_paused&&!_autoPaused)||_finishing)return;
  final last=_lastFixAt;
  if(last==null)return;
  if(DateTime.now().difference(last)<const Duration(seconds:20))return;
  _resubscribe();
 }
 void _resubscribe(){
  if(!_recording||(_paused&&!_autoPaused)||_finishing)return;
  final now=DateTime.now();
  final lastTry=_lastResubAt;
  if(lastTry!=null&&now.difference(lastTry)<const Duration(seconds:5))return;
  _lastResubAt=now;
  final old=_gps;_gps=null;_gpsGeneration++;
  if(old!=null)unawaited(old.cancel());
  _smoother.reset();_lastRawFix=null;_lastRawTimestamp=null;_lastFixAt=now;
  _subscribe();
  if(mounted)setState(()=>_status='GPS reconnecting\u2026');
 }
 ({String text,Color color}) _gpsInfo(){
  final last=_lastFixAt;
  final age=last==null?999:DateTime.now().difference(last).inSeconds;
  if(_paused&&!_autoPaused)return (text:'Paused',color:Soft.muted);
  if(age>8&&!_autoPaused)return (text:'Searching GPS\u2026',color:Soft.orange);
  final a=_lastAccuracy;
  if(a<=0)return (text:'Searching GPS\u2026',color:Soft.orange);
  if(a>500)return (text:'Approximate location only. Turn on Precise location',color:Colors.red);
  if(a>_gpsEngine.maxAccuracyM)return (text:'Weak GPS (${a.round()} m). Move to open sky',color:Soft.orange);
  return (text:'GPS good (${a.round()} m)',color:Colors.green);
 }
 Widget _gpsChip(){
  final i=_gpsInfo();
  return Container(
   padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),
   decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(18),border:Border.all(color:i.color,width:1.5)),
   child:Row(mainAxisSize:MainAxisSize.min,children:[
    Icon(Icons.gps_fixed,size:15,color:i.color),
    const SizedBox(width:6),
    Flexible(child:Text(i.text,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700,color:Soft.ink))),
   ]));
 }
 String _recStatus()=>'Recording \u2022 ${_route.length} GPS points \u2022 ${_gpsEngine.diagnostics.label}';
 void _set(String s){if(!mounted)return;setState(()=>_status=s);final messenger=ScaffoldMessenger.maybeOf(context);messenger?.hideCurrentSnackBar();messenger?.showSnackBar(SnackBar(content:Text(_status)));}
 Future<void> pauseRecording({bool automatic=false})async{if(!_recording||_paused)return;if(automatic){if(mounted)setState((){_paused=true;_autoPaused=true;_status='Auto-paused • standing still';});return;}_gpsGeneration++;await _gps?.cancel();_gps=null;if(mounted)setState((){_paused=true;_autoPaused=false;_status='Paused';});}
 void resumeRecording(){if(!_recording||!_paused)return;final needsSubscription=_gps==null;_gpsEngine.breakSegment();setState((){_paused=false;_autoPaused=false;_resumeGap=true;_lastTimestamp=DateTime.now();_lastMoveAt=DateTime.now();_lastRawFix=null;_lastRawTimestamp=null;_smoother.reset();_status='Recording activity';});if(needsSubscription)_subscribe();}
 Future<void> finishRecording() async {
    if (!_recording || _finishing) return;
    setState(() => _finishing = true);
    try {
      _gpsGeneration++;
      await _gps?.cancel();
      _gps = null;
      _syncEngineTotals();
      final activity = _pendingActivity ??= _buildActivity();
      var save = true;
      if (activity != null && !activity.isMeaningful) save = await _confirmShortActivity(activity.distanceKm);
      if (save) {
        await _saveCells();
        await _saveProgress();
        if (activity != null) await _saveActivity(activity);
      }
      await RecordingDraft.clear();
      unawaited(CloudSync.pushProgress());
      if (!mounted) return;
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _recording=false; _paused=false; _autoPaused=false; _finishing=false; _stopTicker();
        _xp=prefs.getInt(_xpKey)??_xp; _status=save?'Activity saved':'Short activity discarded';
        _pendingActivity = null;
      });
      if (activity != null) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text(save?'Activity saved to your phone':'Short activity discarded')),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() { _finishing=false; _status='Could not save activity. Try Finish again.'; });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('Activity save nahi ho payi. Dobara try karo.')),
      );
    }
  }
  Future<bool> _confirmShortActivity(double km) async {
    final meters = (km * 1000).round();
    final save = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Very short activity'),
        content: Text('This recording is only $meters m long. Recordings under 50 m are not counted in your stats. Save it anyway?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Discard')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Save anyway')),
        ],
      ),
    );
    return save ?? false;
  }
  void _maybePersistDraft({bool force = false}) {
    if (!_recording || _finishing) return;
    final now = DateTime.now();
    final last = _lastDraftAt;
    if (!force && last != null && now.difference(last) < const Duration(seconds: 20)) return;
    _lastDraftAt = now;
    final a = _buildActivity();
    if (a != null) unawaited(RecordingDraft.save(a));
  }
  Future<void> _offerDraftRecovery() async {
    final a = await RecordingDraft.load();
    if (a == null || !mounted || _recording || _starting) return;
    final km = a.distanceKm.toStringAsFixed(2);
    final mins = (a.elapsedSeconds / 60).round();
    final save = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Unfinished activity found'),
        content: Text('Your last recording stopped before it was finished: $km km in about $mins min. Save it to your history?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Discard')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Save activity')),
        ],
      ),
    );
    if (save == true) {
      await _saveActivity(a);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Recovered activity saved')),
        );
      }
    }
    await RecordingDraft.clear();
  }
  void _syncEngineTotals(){_distanceKm=_gpsEngine.distanceM/1000;_movingSeconds=_gpsEngine.movingSeconds;_maxSpeed=math.max(_maxSpeed,_gpsEngine.maxSpeedMps*3.6);}
  Activity? _buildActivity(){if(_route.length<2)return null;return Activity(id:DateTime.now().microsecondsSinceEpoch.toString(),sport:'Run',started:_started??DateTime.now(),ended:DateTime.now(),distanceKm:_distanceKm,elapsedSeconds:DateTime.now().difference(_started??DateTime.now()).inSeconds,movingSeconds:_movingSeconds,elevationGainM:_elevationGain,maxSpeedKmh:_maxSpeed,newCells:_newCells,points:List.unmodifiable(_route));}
 void _onPosition(Position p) {
    if (!mounted || !_recording) return;
    _lastFixAt = DateTime.now();
    _lastAccuracy = p.accuracy;
    final timestamp = p.timestamp;
    // Smooth first and measure distance on the smoothed track: the km shown then matches the route drawn, and
    // GPS jitter no longer inflates distance. Only usable fixes feed the filter.
    final usable = p.accuracy.isFinite && p.accuracy > 0 && p.accuracy <= _gpsEngine.maxAccuracyM;
    final smoothed = usable
        ? _smoother.update(p.latitude, p.longitude, p.accuracy, timestamp)
        : (p.latitude, p.longitude);
    final result = _gpsEngine.process(GpsSample(
      position: LatLng(smoothed.$1, smoothed.$2),
      timestamp: timestamp,
      accuracyM: p.accuracy,
      speedMps: p.speed,
    ));
     _syncEngineTotals();
    if (result.decision == GpsSampleDecision.rejectedInvalid ||
        result.decision == GpsSampleDecision.rejectedSpeed) {
      if (result.decision == GpsSampleDecision.rejectedSpeed) _smoother.reset();
      setState(() { _rejected++; _status = _recStatus(); });
      return;
    }
    if (result.decision == GpsSampleDecision.ignoredSignalGap) {
      _smoother.reset();
      setState(() { _rejected++; _resumeGap = true; _status = _recStatus(); });
      return;
    }
    if (result.autoPaused) {
      _smoother.reset();
      if (!_paused) unawaited(pauseRecording(automatic: true));
      return;
    }
    final point = LatLng(smoothed.$1, smoothed.$2);
    if (_paused && _autoPaused) {
      setState(() {
        _paused = false; _autoPaused = false; _resumeGap = true;
        _status = 'Recording activity';
      });
    }
    if (_route.isEmpty || _resumeGap) {
      _resumeGap = false;
       if (result.distanceM > 0) {
         _carryM += result.distanceM;
         final earned = _carryM ~/ 100;
         _carryM -= earned * 100;
         if (earned > 0) unawaited(_saveProgress());
       }
      _lastAltitude = p.altitude.isFinite ? p.altitude : 0;
      _route.add(ActivityPoint(lat: point.latitude, lng: point.longitude,
        time: timestamp, accuracy: p.accuracy, altitude: p.altitude));
      setState(() {
        _center = point; _lastAccuracy = p.accuracy;
        _status = _recStatus();
      });
      _move(point, null);
      return;
    }
    final meters = result.distanceM;
    if (meters <= 0) {
      setState(() {
        _lastAccuracy = p.accuracy;
        _status = _recStatus();
      });
      return;
    }
    _carryM += meters;
    final earned = _carryM ~/ 100;
    _carryM -= earned * 100;
    if (earned > 0) unawaited(_saveProgress());
    if (p.altitude.isFinite && _lastAltitude != 0 && p.accuracy <= 15) {
      final elevationDelta = p.altitude - _lastAltitude;
      if (elevationDelta > 3) _elevationGain += elevationDelta;
    }
    if (p.altitude.isFinite) _lastAltitude = p.altitude;
    _route.add(ActivityPoint(lat: point.latitude, lng: point.longitude,
      time: timestamp, accuracy: p.accuracy, altitude: p.altitude));
    if (gameConceptEnabled) {
      final capture = _territoryEngine.accept(point);
      if (capture.newlyClaimed) {
        _claimed.add(capture.cell);
        _newCells++;
        _polys = _buildPolys();
        unawaited(_saveCells());
      }
    }
    setState(() {
      _center = point; _lastAccuracy = p.accuracy;
      _status = _recStatus();
    });
    _maybePersistDraft();
    _move(point, null);
  }
 Future<void> _saveProgress()async{final p=await SharedPreferences.getInstance();await p.setDouble(_carryKey,_carryM);}
 Future<void> _saveCells()async{final p=await SharedPreferences.getInstance();await p.setStringList(_cellsKey,_claimed.toList());}
 Future<void> _saveActivity(Activity a)async{final p=await SharedPreferences.getInstance();if(await ActivityStore.contains(a.id))return;await ActivityStore.add(a);unawaited(CloudSync.pushActivity(a));try{await Phase2Runtime.recordActivity(a);}catch(_){/* Phase 2 must not make activity saving fail. */}if(!gameConceptEnabled)return;final old=p.getInt(_coinsKey)??0;final earned=(a.distanceKm*100).floor();await p.setInt(_coinsKey,old+earned);final newXp=(p.getInt(_xpKey)??0)+earned+a.movingSeconds~/60+a.newCells*10;await p.setInt(_xpKey,newXp);if(mounted)setState((){_xp=newXp;});}
 void _move(LatLng p,double? z){if(!_mapReady)return;try{_map.move(p,z??_map.camera.zoom);}catch(_){}}
 List<Polygon> _buildPolys()=>_claimed.map((k){final pts=HexGrid.boundary(k);return pts==null?null:Polygon(points:pts,color:const Color(0x552B8FB8),borderColor:const Color(0xFF2B8FB8),borderStrokeWidth:1);}).whereType<Polygon>().toList();
 @override void dispose(){WidgetsBinding.instance.removeObserver(this);_gpsGeneration++;_gps?.cancel();_ticker?.cancel();super.dispose();}
 @override Widget build(BuildContext c){
 return Scaffold(backgroundColor:Soft.bg,body:SafeArea(child:Stack(children:[
  FlutterMap(mapController:_map,options:MapOptions(initialCenter:_center,initialZoom:15,onMapReady:(){_mapReady=true;_move(_center,16);}),children:[
   TileLayer(urlTemplate:'https://tile.openstreetmap.org/{z}/{x}/{y}.png',userAgentPackageName:'com.territory',
    fallbackUrl:'https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
    evictErrorTileStrategy:EvictErrorTileStrategy.notVisibleRespectMargin,
    errorTileCallback:(tile,error,stackTrace){
     _tileErrors++;_tileError=error.toString().split('\n').first;
     if(_tileErrors==4&&mounted)WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)setState((){});});
    }),
   if(gameConceptEnabled)PolygonLayer(polygons:_polys),
   if(_route.length>1) PolylineLayer(polylines:[Polyline(points:_route.map((e)=>e.latLng).toList(),strokeWidth:5,color:Soft.orange)]),
   MarkerLayer(markers:[Marker(point:_center,width:54,height:54,child:_locationMarker())]),
   RichAttributionWidget(attributions:[TextSourceAttribution('© OpenStreetMap contributors'),TextSourceAttribution('© CARTO')]),
  ]),
  if(_tileErrors>=4)Positioned(top:12,left:12,right:_recording?130:12,child:_tileBanner()),
  if(_recording)Positioned(top:12,right:12,child:_timerChip()),
  if(_recording)Positioned(top:_tileErrors>=4?64:12,left:12,right:130,child:Align(alignment:Alignment.centerLeft,child:_gpsChip())),
  Positioned(right:12,bottom:_recording?260:170,child:Column(children:[_roundButton(Icons.my_location,()=>_move(_center,null))])),
  Positioned(left:12,right:12,bottom:12,child:_recording?_recordingSheet():(gameConceptEnabled?_suggestedSheet():_startSheet())),
  if(_loading)const Center(child:CircularProgressIndicator()),
 ])));
}

Widget _tileBanner()=>Material(color:const Color(0xE61E2226),borderRadius:BorderRadius.circular(14),child:InkWell(borderRadius:BorderRadius.circular(14),onTap:()=>setState((){_tileErrors=0;}),child:Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),child:Text('Map tiles are not loading \u2022 tap to hide\n$_tileError',maxLines:3,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.w700)))));

Widget _locationMarker()=>Stack(alignment:Alignment.center,children:[Container(width:48,height:48,decoration:BoxDecoration(color:const Color(0x332B8FB8),shape:BoxShape.circle)),CustomPaint(size:const Size(34,40),painter:_ConePainter()),Container(width:17,height:17,decoration:BoxDecoration(color:const Color(0xFF3B82F6),shape:BoxShape.circle,border:Border.all(color:Colors.white,width:3)))]);




Widget _timerChip()=>Container(padding:const EdgeInsets.symmetric(horizontal:14,vertical:9),decoration:BoxDecoration(color:Soft.lime,borderRadius:BorderRadius.circular(20)),child:Row(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.timer_outlined,size:18,color:Soft.ink),const SizedBox(width:6),Text(_durShort(),style:const TextStyle(fontWeight:FontWeight.w900,color:Soft.ink))]));

Widget _roundButton(IconData icon,VoidCallback onTap)=>Material(color:Colors.white,shape:const CircleBorder(side:BorderSide(color:Color(0xFFD5DEE5))),child:InkWell(customBorder:const CircleBorder(),onTap:onTap,child:SizedBox(width:46,height:46,child:Icon(icon,color:Soft.ink,size:20))));

Widget _suggestedSheet()=>Container(padding:const EdgeInsets.fromLTRB(14,9,14,14),decoration:BoxDecoration(color:Colors.white,boxShadow:[BoxShadow(color:Colors.black.withOpacity(.10),blurRadius:24,offset:const Offset(0,8))],borderRadius:BorderRadius.circular(28)),child:Column(children:[Container(width:38,height:4,decoration:BoxDecoration(color:const Color(0xFFD5DEE5),borderRadius:BorderRadius.circular(9))),const SizedBox(height:10),Row(children:[const Expanded(child:Text('Suggested captures',style:TextStyle(fontWeight:FontWeight.w800,fontSize:15))),Text('${_claimed.length} cells',style:const TextStyle(color:Colors.black54,fontSize:11))]),const SizedBox(height:8),_captureRow('0.8 km loop · 3 hex','Rival zone, kamzor 🔥'),_captureRow('1.9 km loop · 8 hex','Neutral + Rival, park ke aas-paas'),_captureRow('Defend run · 1.1 km','Tumhari zone protect karo')]));

Widget _startSheet()=>Container(padding:const EdgeInsets.fromLTRB(14,12,14,14),decoration:BoxDecoration(color:Colors.white,boxShadow:[BoxShadow(color:Colors.black.withOpacity(.10),blurRadius:24,offset:const Offset(0,8))],borderRadius:BorderRadius.circular(28)),child:Row(children:[const Expanded(child:Text('Ready to record?',style:TextStyle(fontWeight:FontWeight.w800,fontSize:15))),FilledButton(onPressed:startRecording,style:FilledButton.styleFrom(shape:const StadiumBorder(),backgroundColor:Soft.orange,foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(horizontal:18,vertical:11)),child:const Text('Start'))]));

Widget _captureRow(String title,String sub)=>Container(margin:const EdgeInsets.only(bottom:7),padding:const EdgeInsets.all(10),decoration:BoxDecoration(border:Border.all(color:const Color(0xFFD5DEE5)),borderRadius:BorderRadius.circular(12)),child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w700)),const SizedBox(height:2),Text(sub,style:const TextStyle(fontSize:11,color:Colors.black54))])),FilledButton(onPressed:startRecording,style:FilledButton.styleFrom(shape:const StadiumBorder(),backgroundColor:Soft.orange,foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(horizontal:14,vertical:9)),child:const Text('Start'))]));

Widget _recordingSheet()=>Container(padding:const EdgeInsets.fromLTRB(14,9,14,14),decoration:BoxDecoration(color:Colors.white,boxShadow:[BoxShadow(color:Colors.black.withOpacity(.10),blurRadius:24,offset:const Offset(0,8))],borderRadius:BorderRadius.circular(28)),child:Column(children:[Container(width:38,height:4,decoration:BoxDecoration(color:const Color(0xFFD5DEE5),borderRadius:BorderRadius.circular(9))),const SizedBox(height:8),if(gameConceptEnabled)...[LinearProgressIndicator(value:(_distanceKm/1.9).clamp(0,1),minHeight:6,backgroundColor:Soft.sky,color:Soft.skyDeep),const SizedBox(height:10)],Row(children:[_metric(_durShort(),'Time'),_metric(_pace(),'Pace /km'),_metric(_distanceKm.toStringAsFixed(2),'km')]),if(gameConceptEnabled)...[const SizedBox(height:8),Row(children:[_metric(_newCells.toString(),'Hex in progress'),_metric('${(_distanceKm*0.5).toStringAsFixed(2)}','km² capture'),_metric('${(_distanceKm/1.9*100).clamp(0,100).round()}%','Loop band')])],const SizedBox(height:9),Row(children:[
 Expanded(child:FilledButton(onPressed:(_finishing||_pendingActivity!=null)?null:(_paused?resumeRecording:()=>pauseRecording()),style:FilledButton.styleFrom(shape:const StadiumBorder(),backgroundColor:Soft.sky,foregroundColor:Soft.ink),child:Text(_paused?'Resume':'Pause'))),
 const SizedBox(width:8),
 Expanded(child:FilledButton(onPressed:_finishing?null:finishRecording,style:FilledButton.styleFrom(shape:const StadiumBorder(),backgroundColor:Soft.pill,foregroundColor:Colors.white),child:Text(_finishing?'Saving…':'Finish')))
])]));

Widget _metric(String v,String l)=>Expanded(child:Container(margin:const EdgeInsets.only(right:7),padding:const EdgeInsets.symmetric(vertical:9,horizontal:5),decoration:BoxDecoration(color:Soft.bg,borderRadius:BorderRadius.circular(12)),child:Column(children:[Text(v,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),const SizedBox(height:2),Text(l,style:const TextStyle(fontSize:10,color:Colors.black54))])));

String _durShort(){final s=_started==null?0:DateTime.now().difference(_started!).inSeconds;return '${(s~/60).toString().padLeft(2,'0')}:${(s%60).toString().padLeft(2,'0')}';}
String _pace(){if(_distanceKm<=0||_movingSeconds<=0)return '--:--';final totalMinutes=_movingSeconds/60.0;final minPerKm=totalMinutes/_distanceKm;final mins=minPerKm.floor();final secs=((minPerKm-mins)*60).round();return '${mins.toString().padLeft(2,'0')}:${secs.toString().padLeft(2,'0')}';}



}

class _ConePainter extends CustomPainter{ @override void paint(Canvas c,Size s){final p=Paint()..color=const Color(0x553B82F6);final q=ui.Path()..moveTo(s.width/2,0)..lineTo(s.width*.05,s.height*.9)..quadraticBezierTo(s.width/2,s.height*.55,s.width*.95,s.height*.9)..close();c.drawPath(q,p);} @override bool shouldRepaint(covariant CustomPainter oldDelegate)=>false; }

class ActivityDetailScreen extends StatelessWidget{const ActivityDetailScreen({super.key,required this.activity});final Activity activity;String _dur(int s)=>'${(s~/3600).toString().padLeft(2,'0')}:${((s%3600)~/60).toString().padLeft(2,'0')}:${(s%60).toString().padLeft(2,'0')}';String _pace(){final m=activity.avgPaceMinPerKm;if(m<=0)return'--:--';return'${m.floor()}:${((m-m.floor())*60).round().toString().padLeft(2,'0')}';}
 @override Widget build(BuildContext c)=>Scaffold(backgroundColor:Soft.bg,appBar:AppBar(title:Text('${activity.sport} • ${activity.distanceKm.toStringAsFixed(2)} km')),body:ListView(padding:const EdgeInsets.all(16),children:[Container(height:260,clipBehavior:Clip.antiAlias,decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(20)),child:activity.points.length<2?const Center(child:Text('No route')):FlutterMap(options:MapOptions(initialCenter:activity.points[activity.points.length~/2].latLng,initialZoom:15,interactionOptions:const InteractionOptions(flags:InteractiveFlag.all)),children:[TileLayer(urlTemplate:'https://tile.openstreetmap.org/{z}/{x}/{y}.png',userAgentPackageName:'com.territory'),PolylineLayer(polylines:[Polyline(points:activity.points.map((p)=>p.latLng).toList(),strokeWidth:5,color:Soft.orange)])])),const SizedBox(height:12),ActivityReplayCard(activity:activity),const SizedBox(height:12),_grid([_m('Distance','${activity.distanceKm.toStringAsFixed(2)} km'),_m('Pace','${_pace()}/km'),_m('Moving time',_dur(activity.movingSeconds)),_m('Elapsed',_dur(activity.elapsedSeconds)),_m('Avg speed','${activity.avgSpeedKmh.toStringAsFixed(1)} km/h'),_m('Max speed','${activity.maxSpeedKmh.toStringAsFixed(1)} km/h'),_m('Elevation','${activity.elevationGainM.round()} m'),_m('Territory','+${activity.newCells} cells')]),const SizedBox(height:12),Card(child:ListTile(title:const Text('Route points'),trailing:Text('${activity.points.length}')))]));
 Widget _grid(List<Widget> x)=>GridView.count(crossAxisCount:2,shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),childAspectRatio:2.5,children:x);Widget _m(String a,String b)=>Card(color:Colors.white,elevation:0,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(22)),child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(a,style:const TextStyle(color:Colors.black54,fontSize:11)),Text(b,style:const TextStyle(color:Soft.ink,fontSize:17,fontWeight:FontWeight.w800))])));
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  List<Activity> a = [];
  int cells = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final loaded = await ActivityStore.loadAll();
    if (!mounted) return;
    setState(() {
      a = loaded;
      cells = (p.getStringList(_cellsKey) ?? []).length;
    });
  }

  double get km => a.fold(0, (s, x) => s + x.distanceKm);
  int get _moving => a.fold(0, (s, x) => s + x.movingSeconds);

  String get _name {
    final u = FirebaseAuth.instance.currentUser;
    final n = (u?.displayName ?? '').trim();
    if (n.isNotEmpty) return n;
    return u?.email ?? 'Territory Runner';
  }

  String get _initials {
    final parts = _name
        .split(RegExp(r'[\s@._-]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'TR';
    if (parts.length == 1) {
      return String.fromCharCodes(parts.first.runes.take(2)).toUpperCase();
    }
    return (String.fromCharCode(parts[0].runes.first) +
            String.fromCharCode(parts[1].runes.first))
        .toUpperCase();
  }

  String _time(int s) {
    final h = s ~/ 3600;
    final mi = (s % 3600) ~/ 60;
    return h > 0 ? '${h}h ${mi}m' : '${mi}m';
  }

  Widget _tile(IconData icon, Color tint, String label, String value) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(shape: BoxShape.circle, color: tint),
              child: Icon(icon, size: 19, color: Soft.ink),
            ),
            const SizedBox(height: 10),
            Text(label,
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Soft.ink)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menu(IconData icon, Color tint, String title, String sub,
      VoidCallback onTap,
      {bool danger = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration:
                      BoxDecoration(shape: BoxShape.circle, color: tint),
                  child: Icon(icon,
                      size: 22,
                      color: (danger || tint == Soft.pill)
                          ? Colors.white
                          : Soft.ink),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: danger ? Colors.red.shade700 : Soft.ink)),
                      if (sub.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(sub,
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.grey)),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.grey),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final user = FirebaseAuth.instance.currentUser;
    final hasName = (user?.displayName ?? '').trim().isNotEmpty;
    return Scaffold(
      backgroundColor: Soft.bg,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: [
              const Text('You',
                  style: TextStyle(
                      fontSize: 30,
                      height: 1.05,
                      fontWeight: FontWeight.w900,
                      color: Soft.ink)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: const BoxDecoration(
                          shape: BoxShape.circle, color: Soft.sky),
                      child: Center(
                        child: Text(_initials,
                            style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: Soft.ink)),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: Soft.ink)),
                          if (hasName && (user?.email ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(user!.email!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.grey)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _tile(Icons.directions_run_rounded, Soft.orange,
                      'Activities', '${a.where((x) => x.isMeaningful).length}'),
                  _tile(Icons.route_rounded, Soft.sky, 'Distance',
                      '${km.toStringAsFixed(1)} km'),
                  gameConceptEnabled
                      ? _tile(Icons.terrain_rounded, Soft.lime, 'Territory',
                          '$cells')
                      : _tile(Icons.timer_rounded, Soft.lime, 'Time',
                          _time(_moving)),
                ],
              ),
              const SizedBox(height: 20),
              _menu(
                  Icons.fitness_center_rounded,
                  Soft.sky,
                  'Strength training',
                  'Log sets, reps and weight',
                  () => Navigator.of(c).push(MaterialPageRoute(
                      builder: (_) => const StrengthScreen()))),
              const SizedBox(height: 10),
              _menu(
                  Icons.tune_rounded,
                  Soft.sky,
                  'Personal training profile',
                  'Goals, experience, schedule and equipment',
                  () => Navigator.of(c).push(MaterialPageRoute(
                      builder: (_) => const TrainingProfileScreen()))),
              const SizedBox(height: 10),
              _menu(
                  Icons.accessibility_new_rounded,
                  Soft.lime,
                  'Exercise guides',
                  'Animated form, muscles and common mistakes',
                  () => Navigator.of(c).push(MaterialPageRoute(
                      builder: (_) => const ExerciseGuideListScreen()))),
              const SizedBox(height: 10),
              _menu(Icons.logout_rounded, Soft.pill, 'Log out', '', () async {
                await _signOutEverywhere();
                if (!c.mounted) return;
                Navigator.of(c).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (route) => false);
              }),
              const SizedBox(height: 14),
              _menu(Icons.delete_forever_rounded, Colors.red.shade400,
                  'Delete account',
                  'Removes your account and data on this device', () async {
                final r = await deleteAccountFlow(c);
                if (r == DeleteAccountResult.deleted && c.mounted) {
                  Navigator.of(c).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                      (route) => false);
                }
              }, danger: true),
            ],
          ),
        ),
      ),
    );
  }
}
