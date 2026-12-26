// GUÍA DE MANTENIMIENTO: Implementación del servicio cloud connection. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Configuración opcional de nube. El modo local no necesita credenciales.
import 'package:supabase_flutter/supabase_flutter.dart';

const cloudUrl = String.fromEnvironment('SUPABASE_URL');
const cloudKey = String.fromEnvironment('SUPABASE_ANON_KEY');
SupabaseClient? cloud;
String? cloudError;
User? get cloudUser => cloud?.auth.currentUser;

/// Inicializa Supabase únicamente cuando se proporciona configuración de compilación.
Future<void> initCloud() async {
  if (cloudUrl.isEmpty || cloudKey.isEmpty) return;
  try {
    await Supabase.initialize(url: cloudUrl, publishableKey: cloudKey);
    cloud = Supabase.instance.client;
  } catch (e) {
    cloudError = 'No se pudo conectar el servicio de cuentas. Puedes usar el modo local.';
  }
}
