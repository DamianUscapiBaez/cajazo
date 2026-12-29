// GUÍA DE MANTENIMIENTO: Implementación del servicio cloud connection. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Configuración opcional de nube. El modo local no necesita credenciales.
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const cloudUrl = String.fromEnvironment('SUPABASE_URL');
const cloudKey = String.fromEnvironment('SUPABASE_ANON_KEY');
// La primera versión de Google Play puede ser local; el código de nube se
// conserva y se habilita explícitamente cuando la infraestructura esté lista.
const _googleWebDefine = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

/// Cliente web de Google. Con él, Android entra sin abrir el navegador. Es un
/// dato público: si nube.json lo trae vacío se usa el del proyecto de Cajazo.
const googleWebClientId = _googleWebDefine != '' ? _googleWebDefine
    : cloudUrl == 'https://usbrfjmeiwymjykuhodk.supabase.co'
    ? '620338777624-l9omlsatu4f5b0e3d804c1r0udk5tesr.apps.googleusercontent.com' : '';
const playRelease = bool.fromEnvironment('CAJAZO_PLAY_RELEASE');
const playCloud = bool.fromEnvironment('CAJAZO_PLAY_CLOUD');
bool get cloudConfigured =>
    (!playRelease || playCloud) && cloudUrl.isNotEmpty && cloudKey.isNotEmpty;
SupabaseClient? cloud;
String? cloudError;
User? get cloudUser => cloud?.auth.currentUser;

/// Inicializa Supabase únicamente cuando se proporciona configuración de compilación.
Future<void> initCloud() async {
  if (!cloudConfigured) return;
  try {
    await Supabase.initialize(url: cloudUrl, publishableKey: cloudKey);
    cloud = Supabase.instance.client;
  } catch (e) {
    cloudError = 'No se pudo conectar el servicio de cuentas. Puedes usar el modo local.';
  }
}

bool _googleReady = false;
bool get _nativeGoogle => !kIsWeb && defaultTargetPlatform == TargetPlatform.android &&
    googleWebClientId.isNotEmpty;

/// Entra con Google: ventana de Android si está configurada; si no, el navegador.
Future<void> googleLogin() async {
  final client = cloud;
  if (client == null) {
    throw StateError('El acceso con Google no está disponible en esta versión.');
  }
  if (!_nativeGoogle) {
    await client.auth.signInWithOAuth(OAuthProvider.google,
      redirectTo: kIsWeb ? null : 'com.runia.cajazo://auth',
      authScreenLaunchMode: kIsWeb
          ? LaunchMode.platformDefault : LaunchMode.externalApplication);
    return;
  }
  final google = GoogleSignIn.instance;
  if (!_googleReady) {
    await google.initialize(serverClientId: googleWebClientId);
    _googleReady = true;
  }
  final String? token;
  try {
    token = (await google.authenticate()).authentication.idToken;
  } on GoogleSignInException catch (e) {
    // Android también responde "cancelado" cuando la huella SHA-1 de esta
    // instalación no está registrada en Google (bash tool/google.sh la muestra).
    final detail = e.description ?? '';
    if (detail.contains('[16]') || detail.contains('28444') ||
        e.code == GoogleSignInExceptionCode.clientConfigurationError) {
      throw StateError('Google todavía no reconoce esta instalación (falta su huella SHA-1).');
    }
    if (e.code == GoogleSignInExceptionCode.canceled) {
      throw StateError('No se completó el ingreso con Google. Inténtalo de nuevo.');
    }
    throw StateError('Google no pudo iniciar sesión (${e.code.name}).');
  }
  if (token == null) throw StateError('Google no devolvió la cuenta. Inténtalo de nuevo.');
  await client.auth.signInWithIdToken(provider: OAuthProvider.google, idToken: token);
}

/// Cierra la sesión de este equipo y permite elegir otra cuenta de Google.
Future<void> cloudSignOut() async {
  await cloud?.auth.signOut(scope: SignOutScope.local);
  if (_googleReady) {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) { /* La sesión de la aplicación ya se cerró. */ }
  }
}
