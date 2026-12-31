import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/printers/printer_service.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/compact_dropdown.dart';
import 'package:pos_pro/shared/widgets/form_card.dart';

/// Preferencias de impresión persistidas vía callback. Estado Bluetooth
/// pertenece al servicio nativo, no se guarda como un falso "conectado".
class PrinterSettingsScreen extends StatefulWidget {
  final Data printer;
  final Data company;
  final Future<bool> Function(Data) onSave;
  final Future<void> Function(Data) onSystemTest;
  const PrinterSettingsScreen({super.key, required this.printer, required this.onSave,
    required this.onSystemTest, this.company = const {}});
  @override
  State<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  final service = const PrinterService();
  final formKey = GlobalKey<FormState>();
  late final draft = <String,dynamic>{...widget.printer};
  late final name = TextEditingController(text: '${draft['name'] ?? 'Principal'}');
  List<PrinterDevice> devices = [];
  String? connected, error, info;
  bool busy = false, scanning = false;
  bool get supports => PrinterService.supportsBluetooth;
  String get address => '${draft['bluetoothAddress'] ?? ''}';
  String get paper => '${draft['paper'] ?? '80 mm'}';
  String get link => draft['link'] == 'Bluetooth' && supports && paper != 'A4' ? 'Bluetooth' : 'Sistema';

  @override
  void initState() { super.initState(); status(); }
  @override
  void dispose() { name.dispose(); super.dispose(); }

  Future<void> status() async {
    try {
      final result = await service.connectedAddress();
      if (mounted) setState(() => connected = result);
    } catch (_) { if (mounted) setState(() => connected = null); }
  }

  Future<void> perform(Future<void> Function() action, {bool scan = false}) async {
    if (busy) return;
    setState(() { busy = true; scanning = scan; error = null; info = null; });
    try { await action(); }
    on PlatformException catch (e) { if (mounted) setState(() => error = e.message ?? 'No se pudo completar la operación.'); }
    catch (e) { if (mounted) setState(() => error = 'No se pudo completar: $e'); }
    finally {
      if (mounted) {
        await status();
        if (mounted) setState(() { busy = false; scanning = false; });
      }
    }
  }

  Data config() => {...draft, 'name': name.text.trim(), 'showLogo': draft['showLogo'] != false, 'showFooter': draft['showFooter'] != false,
    'paper': paper, 'link': link, 'copies': printerCopies(draft), 'cut': draft['cut'] == true};

  Future<void> scan() => perform(() async {
    // Si permisos de escaneo o ubicación fallan, conservar los vinculados.
    final paired = await service.paired();
    if (mounted) setState(() => devices = paired);
    final found = await service.scan();
    if (mounted) setState(() => devices = found);
  }, scan: true);

  Future<void> testPrint() => perform(() async {
    if (link == 'Bluetooth') {
      if (address.isEmpty) throw StateError('Selecciona una impresora vinculada.');
      final test = {'id': 'PRUEBA', 'at': stamp(), 'customer': 'Prueba de impresión',
        'company': widget.company, 'lines': [{'name': 'Texto de prueba', 'qty': 1, 'unit': 'Unidad', 'amount': 100}],
        'total': 100, 'payments': {'Efectivo': 100}};
      await service.write(address, ThermalTicket(config()).encode(test));
      if (mounted) setState(() => info = 'Datos enviados. Confirma que la impresora imprimió correctamente.');
    } else {
      await widget.onSystemTest(config());
      if (mounted) setState(() => info = 'Diálogo de impresión del sistema abierto.');
    }
  });

  Future<void> save() => perform(() async {
    if (!formKey.currentState!.validate()) return;
    if (link == 'Bluetooth' && address.isEmpty) throw StateError('Selecciona una impresora vinculada.');
    if (await widget.onSave(config())) {
      if (mounted) Navigator.pop(context);
    } else {
      if (mounted) setState(() => error = 'No se guardó. Conservamos los cambios para reintentar.');
    }
  });

  Widget options() => FormCard(title: 'Preferencias de impresión', icon: Icons.print_outlined,
    contained: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextFormField(controller: name, enabled: !busy, decoration: const InputDecoration(labelText: 'Nombre de la impresora'),
        validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe un nombre' : null),
      const SizedBox(height: 14),
      FormGrid(children: [
        CompactDropdown(label: 'Ancho de papel', value: paper, options: const ['58 mm','80 mm','A4'],
          onChanged: busy ? null : (v) => setState(() { draft['paper'] = v; if (v == 'A4') draft['link'] = 'Sistema'; })),
        CompactDropdown(label: 'Copias', value: '${printerCopies(draft)}',
          options: const ['1','2','3','4','5'], onChanged: busy ? null : (v) => setState(() => draft['copies'] = int.parse(v))),
      ]),
      const SizedBox(height: 14),
      CompactDropdown(label: 'Conexión', value: link, options: ['Sistema', if (supports && paper != 'A4') 'Bluetooth'],
        onChanged: busy ? null : (v) => setState(() => draft['link'] = v)),
      const SizedBox(height: 12),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Imprimir al confirmar venta'),
        value: draft['auto'] == 'Sí', onChanged: busy ? null : (v) => setState(() => draft['auto'] = v ? 'Sí' : 'No')),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Cortar papel'),
        subtitle: const Text('Solo ESC/POS con cortador físico'),
        value: draft['cut'] == true, onChanged: busy || link != 'Bluetooth' ? null : (v) => setState(() => draft['cut'] = v)),
      const SizedBox(height: 8),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Mostrar logo'),
        subtitle: const Text('Usa el logo de Datos de empresa'),
        value: draft['showLogo'] != false, onChanged: busy ? null : (v) => setState(() => draft['showLogo'] = v)),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Mostrar pie del ticket'),
        subtitle: const Text('Usa el mensaje de Datos de empresa'),
        value: draft['showFooter'] != false, onChanged: busy ? null : (v) => setState(() => draft['showFooter'] = v)),
      const SizedBox(height: 12),
      if (link == 'Sistema' && !AppFeatures.pdfAvailable) const Text(AppFeatures.pdfUnavailable),
      if (link == 'Sistema') const Text('Las copias y el corte dependen del controlador de impresión del sistema.'),
      OutlinedButton.icon(onPressed: busy || (link == 'Sistema' && !AppFeatures.pdfAvailable) ? null : testPrint,
        icon: const Icon(Icons.print_outlined), label: const Text('Impresión de prueba')),
    ]));

  Widget bluetooth() => FormCard(title: 'Impresora Bluetooth', icon: Icons.bluetooth,
    contained: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!supports)
        const Text('La impresión se realiza por el sistema en este dispositivo. Bluetooth directo está disponible en Android Classic SPP.')
      else ...[
        Text('Empareja la impresora en Android. Aquí podrás buscarla, seleccionarla y probarla.'),
        const SizedBox(height: 12),
        if (address.isNotEmpty) Card(child: ListTile(
          leading: ToneIcon(connected == address ? Icons.bluetooth_connected : Icons.print_outlined),
          title: Text('${draft['bluetoothName'] ?? 'Predeterminada'}'),
          subtitle: Text(connected == address ? 'Socket conectado · última comprobación' : 'Predeterminada · sin conexión'),
          trailing: IconButton(tooltip: 'Olvidar impresora', onPressed: busy ? null : () => perform(() async {
            await service.disconnect();
            if (mounted) setState(() { draft['bluetoothAddress'] = ''; draft['bluetoothName'] = ''; draft['link'] = 'Sistema'; });
          }), icon: const Icon(Icons.link_off)),
        )),
        if (address.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(onPressed: busy ? null : () => perform(() => connected == address ? service.disconnect() : service.connect(address)),
            icon: Icon(connected == address ? Icons.bluetooth_disabled : Icons.bluetooth_connected),
            label: Text(connected == address ? 'Desconectar' : 'Conectar')),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(onPressed: busy ? null : scan, icon: const Icon(Icons.search),
            label: Text(scanning ? 'Buscando…' : 'Buscar dispositivos')),
          OutlinedButton.icon(onPressed: busy ? null : () => perform(service.openBluetoothSettings),
            icon: const Icon(Icons.settings_outlined), label: const Text('Emparejar en Android')),
        ]),
        const SizedBox(height: 12),
        if (scanning) const LinearProgressIndicator(),
        if (devices.isEmpty && !scanning) const Text('No se han encontrado dispositivos. Pulsa Buscar dispositivos.'),
        for (final device in devices) ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const ToneIcon(Icons.bluetooth, size: 36),
          title: Text(device.name), subtitle: Text('${device.paired ? 'Vinculado' : 'No vinculado'} · ${device.address}'),
          trailing: Icon(device.address == address ? Icons.check_circle : Icons.chevron_right),
          onTap: busy ? null : () async {
            if (!device.paired) { await perform(service.openBluetoothSettings); return; }
            setState(() {
              draft['bluetoothAddress'] = device.address;
              draft['bluetoothName'] = device.name;
              if (paper == 'A4') draft['paper'] = '80 mm';
              draft['link'] = 'Bluetooth';
            });
          },
        ),
      ],
    ]));

  @override
  Widget build(BuildContext context) => PopScope(canPop: !busy, child: Scaffold(
    appBar: AppBar(title: const Text('Impresión y comprobantes'),
      leading: IconButton(tooltip: 'Regresar', onPressed: busy ? null : () => Navigator.pop(context), icon: const Icon(Icons.arrow_back))),
    body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1060),
      child: Form(key: formKey, child: ListView(padding: const EdgeInsets.all(16), children: [
        const CajitaIntro(icon: Icons.print_outlined, title: 'Configura tu impresora',
          detail: 'Selecciona papel, copias y dispositivo predeterminado.'),
        const SizedBox(height: 18),
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12),
          child: Card(child: ListTile(leading: const Icon(Icons.error_outline), title: Text(error!)))),
        if (info != null) Padding(padding: const EdgeInsets.only(bottom: 12),
          child: Card(child: ListTile(leading: const Icon(Icons.info_outline), title: Text(info!)))),
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 12),
        FormGrid(children: [options(), bluetooth()]),
      ]))))),
    bottomNavigationBar: SafeArea(top: false, child: Padding(padding: const EdgeInsets.all(16),
      child: Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : save,
          icon: const Icon(Icons.save_outlined), label: const Text('Guardar cambios'))))))),
  ));
}
