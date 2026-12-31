import 'package:flutter/material.dart';

import 'package:pos_pro/services/backup/backup_file.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';

/// Contraseña nueva para una copia. [share]: enviarla a otra aplicación.
typedef NewBackup = ({String password, bool share});

Future<NewBackup?> askNewBackup(BuildContext context, {required bool canShare}) =>
    showDialog<NewBackup>(context: context, builder: (_) => _NewBackupDialog(canShare));

/// Pide la contraseña de una copia ya hecha. Nulo si se cancela.
Future<String?> askBackupPassword(BuildContext context, {bool wrong = false}) =>
    showDialog<String>(context: context, builder: (_) => _OpenBackupDialog(wrong));

class _Password extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? error;
  final bool autofocus;
  final VoidCallback? onDone;
  final ValueChanged<String>? onChanged;
  const _Password(this.controller, this.label, {this.error, this.autofocus = false, this.onDone, this.onChanged});
  @override
  State<_Password> createState() => _PasswordState();
}

class _PasswordState extends State<_Password> {
  bool _hidden = true;
  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller, autofocus: widget.autofocus, obscureText: _hidden,
    enableSuggestions: false, autocorrect: false, onChanged: widget.onChanged,
    onSubmitted: (_) => widget.onDone?.call(),
    decoration: InputDecoration(labelText: widget.label, errorText: widget.error, errorMaxLines: 3,
      suffixIcon: IconButton(onPressed: () => setState(() => _hidden = !_hidden),
        tooltip: _hidden ? 'Mostrar' : 'Ocultar',
        icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined))));
}

class _NewBackupDialog extends StatefulWidget {
  final bool canShare;
  const _NewBackupDialog(this.canShare);
  @override
  State<_NewBackupDialog> createState() => _NewBackupDialogState();
}

class _NewBackupDialogState extends State<_NewBackupDialog> {
  final _first = TextEditingController(), _second = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _done(bool share) {
    final password = _first.text;
    final problem = password.length < minBackupPassword ? 'Usa al menos $minBackupPassword caracteres.'
        : password != _second.text ? 'Las dos contraseñas no son iguales.' : null;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    Navigator.pop(context, (password: password, share: share));
  }

  void _clean(String _) {
    if (_error != null) setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: 'Protege tu copia', icon: Icons.lock_outline, buttonsWidth: 340,
    message: 'Sin esta contraseña nadie puede abrir la copia, tampoco nosotros. '
        'Anótala en un lugar seguro: si la olvidas, no se puede recuperar.',
    secondary: widget.canShare
        ? OutlinedButton(onPressed: () => _done(true), child: const Text('Enviar a otra app'))
        : OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
    primary: FilledButton(onPressed: () => _done(false), child: const Text('Guardar archivo')),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      _Password(_first, 'Contraseña', autofocus: true, onChanged: _clean),
      const SizedBox(height: 14),
      _Password(_second, 'Repite la contraseña', error: _error, onChanged: _clean),
    ]));
}

class _OpenBackupDialog extends StatefulWidget {
  final bool wrong;
  const _OpenBackupDialog(this.wrong);
  @override
  State<_OpenBackupDialog> createState() => _OpenBackupDialogState();
}

class _OpenBackupDialogState extends State<_OpenBackupDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    if (_text.text.isNotEmpty) Navigator.pop(context, _text.text);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: 'Contraseña de la copia', icon: Icons.lock_open_outlined,
    message: 'Es la que elegiste al exportarla.',
    secondary: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
    primary: FilledButton(onPressed: _done, child: const Text('Abrir')),
    child: _Password(_text, 'Contraseña', autofocus: true, onDone: _done,
      error: widget.wrong ? 'No es correcta, o el archivo está dañado.' : null));
}
