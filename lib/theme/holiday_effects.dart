import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'marea_theme.dart';

enum HolidayMode { automatic, on, off }

/// Device preference only: no account credentials, no changes to playback.
class HolidayEffects {
  static const _key='ui.holidayEffects';
  static const _storage=FlutterSecureStorage();
  static final mode=ValueNotifier<HolidayMode?>(null);

  static bool isChristmas(DateTime date) =>
      date.month==12 || (date.month==1 && date.day<=6);

  static Future<void> initialize() async {
    try {
      final raw=await _storage.read(key:_key);
      if (mode.value==null) mode.value=HolidayMode.values.firstWhere(
        (v)=>v.name==raw,orElse:()=>HolidayMode.automatic);
    } catch (_) {
      mode.value??=HolidayMode.automatic;
    }
  }

  static Future<void> setMode(HolidayMode next) async {
    await _storage.write(key:_key,value:next.name);
    mode.value=next;
  }

  static bool active(HolidayMode? value,DateTime date) =>
      value==HolidayMode.on || (value==HolidayMode.automatic && isChristmas(date));
}

/// Small compositor confined to browsing UI. Animation is not mounted on
/// player routes and is disabled for reduced-motion accessibility settings.
class HolidayOverlay extends StatefulWidget {
  const HolidayOverlay({super.key,required this.child});
  final Widget child;
  @override
  State<HolidayOverlay> createState()=>_HolidayOverlayState();
}

class _HolidayOverlayState extends State<HolidayOverlay> with SingleTickerProviderStateMixin,WidgetsBindingObserver {
  late final AnimationController _clock=AnimationController(vsync:this,duration:const Duration(seconds:26));
  late final _flakes=List.generate(32,(i){
    final r=math.Random(1234+i*17);
    return (r.nextDouble(),r.nextDouble(),.6+r.nextDouble()*2.2,1.0+(i%3));
  });
  bool _foreground=true;
  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HolidayEffects.mode.addListener(_changed);
  }
  void _changed(){if(mounted)setState((){});}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(mounted)setState(()=>_foreground=state==AppLifecycleState.resumed);
  }
  @override
  void dispose(){
    HolidayEffects.mode.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context){
    final show=HolidayEffects.active(HolidayEffects.mode.value,DateTime.now()) &&
        !MediaQuery.disableAnimationsOf(context) && TickerMode.of(context) &&
        (ModalRoute.of(context)?.isCurrent??true) && _foreground;
    if(show && !_clock.isAnimating){_clock.repeat();}
    if(!show && _clock.isAnimating){_clock.stop();}
    if(!show)return widget.child;
    return Stack(fit:StackFit.passthrough,children:[
      widget.child,
      Positioned.fill(child:IgnorePointer(child:ExcludeSemantics(
        child:RepaintBoundary(child:CustomPaint(painter:_SnowPainter(_clock,_flakes))),
      ))),
    ]);
  }
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.clock,this.flakes):super(repaint:clock);
  final Animation<double> clock;
  final List<(double,double,double,double)> flakes;
  @override
  void paint(Canvas canvas,Size size){
    if(size.isEmpty)return;
    final t=clock.value;
    final p=Paint();
    for(var i=0;i<flakes.length;i++){
      final (x,y,r,speed)=flakes[i];
      final pos=Offset((x*size.width+math.sin((y+t)*math.pi*4)*10)%size.width,
        ((y+t*speed)%1)*size.height);
      p.color=MareaColors.foam.withValues(alpha:.12+radiusAlpha(r));
      canvas.drawCircle(pos,r,p);
    }
    // A restrained festive string of tiny teal/coral/gold lights at top edge.
    final spacing=size.width/12;
    for(var i=0;i<12;i++){
      final x=(i+.5)*spacing;
      final y=2+math.sin(i*1.1)*1.5;
      final c=[MareaColors.coral,MareaColors.lagoon,const Color(0xFFFFD18A)][i%3];
      p.color=c.withValues(alpha:.14);
      canvas.drawCircle(Offset(x,y),4,p);
      p.color=c.withValues(alpha:.65);
      canvas.drawCircle(Offset(x,y),1.7,p);
    }
  }
  double radiusAlpha(double r)=>r*.035;
  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate)=>oldDelegate.clock!=clock||oldDelegate.flakes!=flakes;
}

class HolidayModeSelector extends StatelessWidget{
  const HolidayModeSelector({super.key});
  @override
  Widget build(BuildContext context){
    final es=Localizations.localeOf(context).languageCode=='es';
    return ValueListenableBuilder<HolidayMode?>(
      valueListenable:HolidayEffects.mode,
      builder:(context,value,_)=>ListTile(
        contentPadding:EdgeInsets.zero,
        leading:const Icon(Icons.ac_unit),
        title:Text(es?'Modo navideño':'Holiday effects'),
        subtitle:Text(es?'Nieve y luces en la navegación':'Snow and lights while browsing'),
        trailing:DropdownButton<HolidayMode>(
          value:value??HolidayMode.automatic,
          items:[
            DropdownMenuItem(value:HolidayMode.automatic,child:Text(es?'Automático':'Automatic')),
            DropdownMenuItem(value:HolidayMode.on,child:Text(es?'Activado':'On')),
            DropdownMenuItem(value:HolidayMode.off,child:Text(es?'Desactivado':'Off')),
          ],
          onChanged:(next)async{
            if(next==null)return;
            try{await HolidayEffects.setMode(next);}
            catch(_){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content:Text(es?'No se pudo guardar el ajuste':'Unable to save preference')));}
          },
        ),
      ),
    );
  }
}
