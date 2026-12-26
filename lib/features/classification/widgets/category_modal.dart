// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// Modal reusable. Para categorías permite preparar las subcategorías antes de guardar.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_input.dart';
import 'package:pos_pro/shared/widgets/app_select.dart';

Future<String?> showClassificationEditor(
  BuildContext context,
  ClassificationRepository repo,
  ClassificationKind kind, {
  Data? old,
  String? parent,
}) => adaptiveModal<String>(context,
    _ClassificationEditor(repo: repo, kind: kind, old: old, parent: parent),
    dismissible: false);

class _ClassificationEditor extends StatefulWidget {
  final ClassificationRepository repo;
  final ClassificationKind kind;
  final Data? old;
  final String? parent;

  const _ClassificationEditor({
    required this.repo,
    required this.kind,
    this.old,
    this.parent,
  });

  @override
  State<_ClassificationEditor> createState() => _ClassificationEditorState();
}

class _ClassificationEditorState extends State<_ClassificationEditor> {
  final formKey = GlobalKey<FormState>();
  final childInput = TextEditingController();
  final drafts = <String>[];
  late String name = widget.old?['name']?.toString() ?? '';
  late String? parent =
      widget.old?['parent']?.toString() ??
      widget.parent ??
      widget.repo.names(ClassificationKind.category).firstOrNull;
  bool busy = false;
  String? error, childError;

  bool get isCategory => widget.kind == ClassificationKind.category;
  bool get isChild => widget.kind == ClassificationKind.subcategory;
  String? get original => widget.old?['name']?.toString();

  @override
  void dispose() {
    childInput.dispose();
    super.dispose();
  }

  // Se puede agregar una rama aunque aún no exista su categoría en la BD.
  // La transacción final valida nuevamente todos los nombres.
  void addChild() {
    if (busy) return;
    final value = childInput.text.trim();
    if (value.isEmpty) {
      setState(() => childError = 'Escribe el nombre de la subcategoría');
      return;
    }
    final issue = widget.repo.validateNewChildren([...drafts, value]);
    if (issue != null) {
      setState(() => childError = issue);
      return;
    }
    setState(() {
      drafts.add(value);
      childInput.clear();
      childError = null;
      error = null;
    });
  }

  Future<void> save() async {
    if (busy || !formKey.currentState!.validate()) return;
    final pending = childInput.text.trim();
    final additions = widget.repo.shop.subcategoriesEnabled
        ? [...drafts, if (pending.isNotEmpty) pending]
        : <String>[];
    final issue = isCategory
        ? widget.repo.validateCategoryTree(name, additions, original: original)
        : widget.repo.validate(
            widget.kind,
            name,
            original: original,
            parent: parent,
          );
    if (issue != null) {
      setState(() => error = issue);
      return;
    }
    setState(() {
      busy = true;
      error = null;
      childError = null;
    });
    try {
      final ok = isCategory
          ? await widget.repo.upsertCategoryTree(
              name,
              additions,
              original: original,
            )
          : await widget.repo.upsert(
              widget.kind,
              name,
              original: original,
              parent: parent,
            );
      if (!mounted) return;
      if (ok) {
        Navigator.pop(context, name.trim());
      } else {
        setState(() {
          busy = false;
          error = 'No se pudo guardar. Inténtalo de nuevo.';
        });
      }
    } catch (_) {
      if (mounted)
        setState(() {
          busy = false;
          error = 'No se pudo guardar. Inténtalo de nuevo.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final oldChildren = original == null || !isCategory
        ? const <String>[]
        : widget.repo
              .rows(ClassificationKind.subcategory)
              .where((r) => r['parent'] == original)
              .map((r) => r['name'].toString())
              .toList();

    return PopScope(
      canPop: !busy,
      child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 520, maxHeight: MediaQuery.sizeOf(context).height * .82),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 12, 16),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(
                        isCategory
                            ? Icons.create_new_folder_outlined
                            : isChild
                            ? Icons.account_tree_outlined
                            : Icons.edit_outlined,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${original == null ? 'Nueva' : 'Editar'} ${widget.kind.singular}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: busy ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isChild) ...[
                          AppSelect(
                            label: 'Categoría principal',
                            value: parent ?? 'Seleccionar',
                            leading: Icon(
                              Icons.folder_outlined,
                              color: colors.primary,
                              size: 19,
                            ),
                            onTap: busy || widget.parent != null
                                ? null
                                : () async {
                                    final chosen = await selectOption(
                                      context,
                                      'Categorías',
                                      widget.repo.names(
                                        ClassificationKind.category,
                                      ),
                                      selected: parent,
                                    );
                                    if (mounted && chosen != null)
                                      setState(() => parent = chosen);
                                  },
                          ),
                          const SizedBox(height: 18),
                        ],
                        AppInput(
                          label: isChild
                              ? 'Nombre de la subcategoría'
                              : 'Nombre',
                          value: name,
                          hint: isCategory
                              ? 'Ej. Ropa y accesorios'
                              : isChild
                              ? 'Ej. Polos'
                              : 'Escribe el nombre',
                          readOnly: busy,
                          onChanged: (value) {
                            name = value;
                            if (error != null) setState(() => error = null);
                          },
                          validator: (value) {
                            final text = (value ?? '').trim();
                            if (text.isEmpty) return 'Completa este campo';
                            if (text.length > 80) return 'Máximo 80 caracteres';
                            return null;
                          },
                        ),
                        if (isCategory &&
                            widget.repo.shop.subcategoriesEnabled) ...[
                          const SizedBox(height: 22),
                          Text(
                            'Subcategorías (opcional)',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Agrega las ramas que necesites. También podrás hacerlo después desde el árbol.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (oldChildren.isNotEmpty) ...[
                            for (final child in oldChildren)
                              _DraftRow(name: child),
                            const SizedBox(height: 8),
                            Text(
                              'Edita o elimina las existentes desde el árbol.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          for (var index = 0; index < drafts.length; index++)
                            _DraftRow(
                              name: drafts[index],
                              onRemove: busy
                                  ? null
                                  : () => setState(() {
                                      drafts.removeAt(index);
                                      childError = null;
                                    }),
                            ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: childInput,
                                  readOnly: busy,
                                  onChanged: (_) {
                                    if (childError != null)
                                      setState(() => childError = null);
                                  },
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => addChild(),
                                  decoration: cleanInputDecoration(
                                    context,
                                    hint: 'Ej. Camisas',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: 'Agregar subcategoría al borrador',
                                onPressed: busy ? null : addChild,
                                icon: const Icon(Icons.add),
                              ),
                            ],
                          ),
                          if (childError != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                childError!,
                                style: TextStyle(color: colors.error),
                              ),
                            ),
                        ],
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Text(
                              error!,
                              style: TextStyle(
                                color: colors.error,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy ? null : () => Navigator.pop(context),
                        child: const Text('Cancelar'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: busy ? null : save,
                        child: busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Guardar'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    );
  }
}

class _DraftRow extends StatelessWidget {
  final String name;
  final VoidCallback? onRemove;
  const _DraftRow({required this.name, this.onRemove});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: .055),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          children: [
            Icon(
              Icons.subdirectory_arrow_right,
              size: 19,
              color: colors.primary,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(name)),
            if (onRemove != null)
              IconButton(
                tooltip: 'Quitar del borrador',
                onPressed: onRemove,
                icon: const Icon(Icons.close, size: 18),
              )
            else
              const SizedBox(height: 36),
          ],
        ),
      ),
    );
  }
}
