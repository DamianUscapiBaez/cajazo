/// Mantener los valores persistidos anteriores; la presentación tiene nombres nuevos.
enum QuoteTemplate {
  executive('Clásica', 'Ejecutivo limpio', 'Cabecera institucional y resumen claro'),
  compact('Minimal', 'Comercial compacto', 'Detalle de precios con poco espacio'),
  editorial('Profesional', 'Editorial A4', 'Composición vertical y total destacado');

  final String key, title, description;
  const QuoteTemplate(this.key, this.title, this.description);
  static QuoteTemplate parse(Object? value) => values.firstWhere(
    (t) => t.key == value || t.title == value, orElse: () => executive);
}
