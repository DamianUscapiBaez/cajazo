// GUÍA DE MANTENIMIENTO: Implementación del servicio cloud connection. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Configuración opcional de nube. El modo local no necesita credenciales.
import 'package:supabase_flutter/supabase_flutter.dart';

const cloudUrl = String.fromEnvironment('SUPABASE_URL');
const cloudKey = String.fromEnvironment('SUPABASE_ANON_KEY');
// La primera versión de Google Play puede ser local; el código de nube se
// conserva y se habilita explícitamente cuando la infraestructura esté lista.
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
