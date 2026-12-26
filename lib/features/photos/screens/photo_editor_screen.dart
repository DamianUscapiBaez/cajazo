import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import 'package:pos_pro/services/photos/photo_engine.dart';
import 'package:pos_pro/services/photos/photo_run.dart';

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

class _PhotoStudioState extends State<_PhotoStudio> {
  Uint8List? image;
  double aspect = 1;
  int turns = 0, size = 800;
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
      image = Uint8List.fromList(img.encodeJpg(oriented, quality: 85));
    } catch (e) { error = e.toString(); }
  }
  double get ratio => turns.isOdd ? 1 / aspect : aspect;
  void preset(double? target) {
    setState(() {
      final w = target == null ? 1.0 : math.min(1.0, target / ratio);
      final h = target == null ? 1.0 : math.min(1.0, ratio / target);
      crop = Rect.fromCenter(center: const Offset(.5,.5), width: w, height: h);
    });
  }
  void rotate(int delta) => setState(() {
    turns = (turns + delta) % 4;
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
    final spec=<String,dynamic>{'size':size,'rotation':turns*90,'crop':0.0,'enhance':false,
      'cropRect':[crop.left,crop.top,crop.right,crop.bottom]};
    final current=launchPhoto({'source':widget.source,...spec});
    task=current;
    try {
      final result=await current.result.timeout(const Duration(minutes:3));
      if(mounted && identical(task,current)) Navigator.pop(context,{...spec,'preview':result});
    } catch(e) {
      current.cancel();
      if(mounted && identical(task,current)) setState(()=>error=e.toString());
    } finally {
      if(mounted && identical(task,current)) setState(() {busy=false;task=null;});
    }
  }
  @override
  void dispose(){task?.cancel();super.dispose();}
  @override
  Widget build(BuildContext context){
    final c=Theme.of(context).colorScheme;
    return Scaffold(appBar:AppBar(title:const Text('Editar fotografía'),actions:[
      TextButton(style:TextButton.styleFrom(foregroundColor:Theme.of(context).appBarTheme.foregroundColor),
        onPressed:busy||image==null?null:save,child:const Text('Guardar'))]),
      body:SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:900),
        child:Column(children:[
          Expanded(child:Padding(padding:const EdgeInsets.all(20),child:LayoutBuilder(builder:(_,b){
            if(image==null)return Center(child:Text(error??'No se pudo abrir la foto'));
            final w=math.min(b.maxWidth,b.maxHeight*ratio), h=w/ratio;
            final bounds=Size(w,h);
            return Center(child:SizedBox(width:w,height:h,child:GestureDetector(
              onPanStart:busy?null:(e)=>start(e.localPosition,bounds),
              onPanUpdate:busy?null:(e)=>drag(e.delta,bounds),
              child:Stack(fit:StackFit.expand,children:[
                RotatedBox(quarterTurns:turns,child:Image.memory(image!,fit:BoxFit.fill)),
                CustomPaint(painter:_CropOverlay(crop)),
              ]))));
          }))),
          const Padding(padding:EdgeInsets.all(8),child:Text('Arrastra las esquinas o mueve el área de recorte')),
          if(error!=null) Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:TextStyle(color:c.error))),
          if(busy) const LinearProgressIndicator(),
          Wrap(alignment:WrapAlignment.center,spacing:8,children:[
            OutlinedButton(onPressed:busy?null:()=>preset(null),child:const Text('Libre')),
            OutlinedButton(onPressed:busy?null:()=>preset(1),child:const Text('1:1')),
            OutlinedButton(onPressed:busy?null:()=>preset(4/3),child:const Text('4:3')),
          ]),
          Wrap(alignment:WrapAlignment.center,crossAxisAlignment:WrapCrossAlignment.center,children:[
            IconButton(tooltip:'Girar izquierda',onPressed:busy?null:()=>rotate(-1),icon:const Icon(Icons.rotate_left)),
            IconButton(tooltip:'Girar derecha',onPressed:busy?null:()=>rotate(1),icon:const Icon(Icons.rotate_right)),
            IconButton(tooltip:'Restablecer',onPressed:busy?null:()=>setState((){turns=0;crop=const Rect.fromLTRB(0,0,1,1);}),icon:const Icon(Icons.restart_alt)),
            DropdownButton<int>(value:size,items:[for(final n in [400,800,1024]) DropdownMenuItem(value:n,child:Text('$n px'))],onChanged:busy?null:(v)=>setState(()=>size=v??800)),
          ]),
          const SizedBox(height:12),
        ])))));
  }
}
class _CropOverlay extends CustomPainter {
  final Rect crop;
  _CropOverlay(this.crop);
  @override
  void paint(Canvas canvas,Size size){
    final r=Rect.fromLTRB(crop.left*size.width,crop.top*size.height,crop.right*size.width,crop.bottom*size.height);
    final mask=Path()..addRect(Offset.zero&size)..addRect(r)..fillType=PathFillType.evenOdd;
    canvas.drawPath(mask,Paint()..color=Colors.black54);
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
  bool shouldRepaint(covariant _CropOverlay oldDelegate)=>oldDelegate.crop!=crop;
}
