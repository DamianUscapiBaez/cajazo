import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/services/photos/photo_cutout.dart';
import 'package:pos_pro/services/photos/photo_engine.dart';
import 'package:pos_pro/services/photos/photo_run.dart';
import 'package:pos_pro/shared/error_text.dart';

String processPhoto(String raw, {bool enhance = false}) =>
    renderPhoto({'source': raw, 'size': 800, 'enhance': enhance});

Future<PhotoSpec?> photoStudio(BuildContext context, String source,
    {String performance = 'light'}) => Navigator.of(context).push<PhotoSpec>(
      MaterialPageRoute(builder: (_) => _PhotoStudio(source)),
    );

class _PhotoStudio extends StatefulWidget {
  final String source;
  const _PhotoStudio(this.source);
  @override
  State<_PhotoStudio> createState() => _PhotoStudioState();
}

enum _Tool { crop, light, cutout }

class _PhotoStudioState extends State<_PhotoStudio> {
  Uint8List? image;
  double aspect = 1;
  int turns = 0;
  static const size = 800;
  _Tool tool = _Tool.crop;
  // `original` siempre se conserva: quitar el fondo se puede deshacer.
  Uint8List? original, cutout;
  double light = 0, suggested = .5;
  bool cutting = false;
  double? shape;
  Rect crop = const Rect.fromLTRB(0, 0, 1, 1);
  String? error;
  PhotoExecution? task;
  bool busy = false;
  int handle = -1;
  @override
  void initState() {
    super.initState();
    try {
      if (widget.source.length > 5500000) throw const FormatException('Foto demasiado grande');
      img.Decoder.defaultMaxPixels = 4 * 1024 * 1024;
      final decoded = img.decodeImage(base64Decode(widget.source), frame: 0);
      if (decoded == null) throw const FormatException('Foto inválida');
      final oriented = img.bakeOrientation(decoded);
      aspect = oriented.width / oriented.height;
      suggested = suggestedLight(oriented);
      image = original = Uint8List.fromList(img.encodeJpg(oriented, quality: 90));
    } catch (e) { error = errorText(e); }
  }
  double get ratio => turns.isOdd ? 1 / aspect : aspect;
  void preset(double? target) {
    setState(() {
      shape = target;
      final w = target == null ? 1.0 : math.min(1.0, target / ratio);
      final h = target == null ? 1.0 : math.min(1.0, ratio / target);
      crop = Rect.fromCenter(center: const Offset(.5,.5), width: w, height: h);
    });
  }
  void rotate(int delta) => setState(() {
    turns = (turns + delta) % 4;
    shape = null;
    crop = const Rect.fromLTRB(0,0,1,1);
  });
  void start(Offset p, Size s) {
    final corners = [crop.topLeft,crop.topRight,crop.bottomLeft,crop.bottomRight];
    handle = -1;
    double best = 32;
    for (var i=0;i<4;i++) {
      final d = (p - Offset(corners[i].dx*s.width,corners[i].dy*s.height)).distance;
      if (d < best) { best=d; handle=i; }
    }
    if (handle == -1 && crop.contains(Offset(p.dx/s.width,p.dy/s.height))) handle=4;
  }
  void drag(Offset d, Size s) {
    if (handle < 0) return;
    final dx=d.dx/s.width, dy=d.dy/s.height;
    double clamp(double v,double lo,double hi)=>v.clamp(lo,hi).toDouble();
    setState(() {
      if (handle==4) {
        crop=crop.shift(Offset(clamp(dx,-crop.left,1-crop.right),clamp(dy,-crop.top,1-crop.bottom)));
      } else {
        shape=null;
        crop=Rect.fromLTRB(
          handle==0||handle==2?clamp(crop.left+dx,0,crop.right-.05):crop.left,
          handle==0||handle==1?clamp(crop.top+dy,0,crop.bottom-.05):crop.top,
          handle==1||handle==3?clamp(crop.right+dx,crop.left+.05,1):crop.right,
          handle==2||handle==3?clamp(crop.bottom+dy,crop.top+.05,1):crop.bottom);
      }
    });
  }
  Future<void> save() async {
    setState(() {busy=true;error=null;});
    final spec=<String,dynamic>{'size':size,'rotation':turns*90,'crop':0.0,'enhance':false,'light':light,
      'cropRect':[crop.left,crop.top,crop.right,crop.bottom]};
    final current=launchPhoto({'source':base64Encode(image!),...spec});
    task=current;
    try {
      final result=await current.result.timeout(const Duration(minutes:3));
      if(mounted && identical(task,current)) Navigator.pop(context,{...spec,'preview':result});
    } catch(e) {
      current.cancel();
      if(mounted && identical(task,current)) setState(()=>error=errorText(e));
    } finally {
      if(mounted && identical(task,current)) setState(() {busy=false;task=null;});
    }
  }
  /// Primera vez: separa el producto. Después solo alterna entre las dos fotos.
  Future<void> toggleCutout() async {
    if (cutout != null) {
      setState(() => image = identical(image, cutout) ? original : cutout);
      return;
    }
    setState(() { cutting = true; error = null; });
    try {
      final result = await cutoutPhoto(original!);
      if (mounted) setState(() => image = cutout = result);
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => cutting = false);
    }
  }

  void restore() => setState(() {
    turns = 0; light = 0; shape = null; error = null; image = original;
    crop = const Rect.fromLTRB(0, 0, 1, 1);
  });

  @override
  void dispose() { task?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final waiting = busy || cutting;
    return Scaffold(
      appBar: AppBar(title: const Text('Editar foto'), actions: [
        IconButton(tooltip: 'Restablecer', onPressed: waiting || image == null ? null : restore,
          icon: const Icon(Icons.restart_alt)),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).appBarTheme.foregroundColor),
          onPressed: waiting || image == null ? null : save, child: const Text('Guardar')),
        const SizedBox(width: 8),
      ]),
      body: SafeArea(child: Column(children: [
        Expanded(child: ColoredBox(color: const Color(0xff081624),
          child: Padding(padding: const EdgeInsets.fromLTRB(20, 32, 20, 20), child: preview(waiting)))),
        SizedBox(height: 4, child: waiting ? const LinearProgressIndicator() : null),
        if (error != null) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(error!, textAlign: TextAlign.center, style: TextStyle(color: cs.error))),
        ConstrainedBox(constraints: const BoxConstraints(minHeight: 72, maxWidth: 560),
          child: Center(heightFactor: 1, child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: options(waiting)))),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: Row(children: [
            toolButton(_Tool.crop, Icons.crop, 'Recortar', waiting),
            toolButton(_Tool.light, Icons.wb_sunny_outlined, 'Aclarar', waiting),
            if (cutoutAvailable)
              toolButton(_Tool.cutout, Icons.auto_fix_high, 'Quitar fondo', waiting),
          ]))),
      ])),
    );
  }

  Widget preview(bool waiting) => LayoutBuilder(builder: (_, b) {
    if (image == null) {
      return Center(child: Text(error ?? 'No se pudo abrir la foto',
        style: const TextStyle(color: Colors.white)));
    }
    final w = math.min(b.maxWidth, b.maxHeight * ratio), h = w / ratio;
    final bounds = Size(w, h);
    final (gain, lift) = lightCurve(light);
    final cropping = tool == _Tool.crop && !waiting;
    return Center(child: SizedBox(width: w, height: h, child: GestureDetector(
      onPanStart: cropping ? (e) => start(e.localPosition, bounds) : null,
      onPanUpdate: cropping ? (e) => drag(e.delta, bounds) : null,
      child: Stack(fit: StackFit.expand, children: [
        ColorFiltered(
          colorFilter: ColorFilter.matrix([
            gain, 0, 0, 0, lift, 0, gain, 0, 0, lift, 0, 0, gain, 0, lift, 0, 0, 0, 1, 0]),
          child: RotatedBox(quarterTurns: turns,
            child: Image.memory(image!, fit: BoxFit.fill, gaplessPlayback: true))),
        CustomPaint(painter: _CropOverlay(crop, tool == _Tool.crop)),
      ]))));
  });

  Widget toolButton(_Tool value, IconData icon, String label, bool waiting) {
    final cs = Theme.of(context).colorScheme;
    final on = tool == value;
    final ink = on ? cs.onPrimaryFixed : cs.onSurfaceVariant;
    return Expanded(child: Semantics(selected: on, button: true, child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: waiting ? null : () {
        setState(() {
          tool = value;
          if (value == _Tool.light && light == 0) light = suggested;
        });
        if (value == _Tool.cutout && cutout == null) toggleCutout();
      },
      child: Ink(
        decoration: BoxDecoration(color: on ? cs.primaryFixed : null,
          borderRadius: BorderRadius.circular(AppRadius.md)),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 24, color: ink),
          const SizedBox(height: 4),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(
            fontSize: 13, color: ink, fontWeight: on ? FontWeight.w700 : FontWeight.w400)),
        ])))));
  }

  Widget options(bool waiting) => switch (tool) {
    _Tool.crop => Wrap(alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
        IconButton(tooltip: 'Girar a la izquierda', onPressed: waiting ? null : () => rotate(-1),
          icon: const Icon(Icons.rotate_left)),
        for (final (label, value) in const [('Libre', null), ('Cuadrada', 1.0), ('4:3', 4 / 3)])
          ChoiceChip(label: Text(label), selected: shape == value, showCheckmark: false,
            onSelected: waiting ? null : (_) => preset(value)),
        IconButton(tooltip: 'Girar a la derecha', onPressed: waiting ? null : () => rotate(1),
          icon: const Icon(Icons.rotate_right)),
      ]),
    _Tool.light => Row(children: [
      const Icon(Icons.brightness_low), Expanded(child: Slider(value: light,
        semanticFormatterCallback: (v) => '${(v * 100).round()} por ciento',
        onChanged: waiting ? null : (v) => setState(() => light = v))),
      const Icon(Icons.brightness_high)]),
    _Tool.cutout => cutting ? const Text('Separando el producto…')
      : cutout == null ? FilledButton(onPressed: waiting ? null : toggleCutout,
          child: const Text('Intentar otra vez'))
      : SwitchListTile(title: const Text('Fondo blanco'), value: identical(image, cutout),
          onChanged: waiting ? null : (_) => toggleCutout()),
  };
}

class _CropOverlay extends CustomPainter {
  final Rect crop;
  final bool active;
  _CropOverlay(this.crop, this.active);
  @override
  void paint(Canvas canvas,Size size){
    final r=Rect.fromLTRB(crop.left*size.width,crop.top*size.height,crop.right*size.width,crop.bottom*size.height);
    final mask=Path()..addRect(Offset.zero&size)..addRect(r)..fillType=PathFillType.evenOdd;
    canvas.drawPath(mask,Paint()..color=Colors.black54);
    if(!active) return;
    final line=Paint()..color=Colors.white..strokeWidth=1.5..style=PaintingStyle.stroke;
    canvas.drawRect(r,line);
    for(final f in [1/3,2/3]){
      canvas.drawLine(Offset(r.left+r.width*f,r.top),Offset(r.left+r.width*f,r.bottom),line);
      canvas.drawLine(Offset(r.left,r.top+r.height*f),Offset(r.right,r.top+r.height*f),line);
    }
    for(final p in [r.topLeft,r.topRight,r.bottomLeft,r.bottomRight]){
      canvas.drawCircle(p,6,Paint()..color=Colors.white);
    }
  }
  @override
  bool shouldRepaint(covariant _CropOverlay oldDelegate)=>oldDelegate.crop!=crop||oldDelegate.active!=active;
}
