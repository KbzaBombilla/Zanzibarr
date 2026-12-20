import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../metadata/metadata_service.dart';
import '../theme/marea_theme.dart';

/// Public TMDB artwork only. It never uses the private local library.
class WelcomePosters extends StatefulWidget {
  const WelcomePosters({super.key, required this.wide, this.load});
  final bool wide;
  final Future<List<String>> Function()? load;
  @override
  State<WelcomePosters> createState() => _WelcomePostersState();
}

class _WelcomePostersState extends State<WelcomePosters> {
  final _random = math.Random();
  List<String> _pool = const [], _visible = const [];
  Timer? _timer;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _timer=Timer.periodic(const Duration(seconds: 9), (_) {
      if (mounted && !MediaQuery.disableAnimationsOf(context) && TickerMode.of(context)) _shuffle();
    });
  }

  Future<void> _load() async {
    try {
      final result=await (widget.load ?? MetadataService.shared.welcomePosterUrls)();
      if (!mounted) return;
      _pool=result.toSet().toList();
      _shuffle();
    } catch (_) {}
  }

  void _shuffle() {
    if (_pool.isEmpty) return;
    final options=List<String>.of(_pool)..shuffle(_random);
    // Randomise without immediately repeating the previous group where possible.
    final unique=[...options.where((x)=>!_visible.contains(x)),...options.where(_visible.contains)];
    setState(() { _visible=unique.take(5).toList(); _revision++; });
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  Widget _placeholder(int i) => ColoredBox(
    color: i.isEven ? MareaColors.deepGlow : MareaColors.surface2,
    child: const Center(child: MareaMark(size: 38)),
  );

  Widget _poster(int index, double width, double height) {
    final url=index<_visible.length?_visible[index]:null;
    return Transform.rotate(
      angle: -.15,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: width,height: height,
          child: url==null?_placeholder(index):Image.network(
            url, fit: BoxFit.cover, cacheWidth: 342,
            errorBuilder: (_,_,_)=>_placeholder(index),
            frameBuilder: (context,child,frame,sync) => frame!=null||sync?child:_placeholder(index),
          )),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme=Theme.of(context), color=theme.scaffoldBackgroundColor;
    final height=widget.wide?260.0:164.0;
    return ExcludeSemantics(child: ClipRect(child: SizedBox(height:height,width:double.infinity,
      child: Stack(fit:StackFit.expand,children:[
        LayoutBuilder(builder:(context,constraints){
          final width=constraints.maxWidth/3.5;
          return AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)?Duration.zero:const Duration(milliseconds:700),
            child: OverflowBox(
              key: ValueKey(_revision), minWidth:0,maxWidth:width*5+40,
              minHeight:height*1.65,maxHeight:height*1.65,
              alignment:Alignment.center,
              child: Row(mainAxisSize:MainAxisSize.min,children:[
                for(var i=0;i<5;i++) Padding(padding:const EdgeInsets.symmetric(horizontal:4),
                  child:Transform.translate(offset:Offset(0,i.isEven?-12:8),
                    child:_poster(i,width,height*1.42))),
              ]),
            ),
          );
        }),
        DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
          begin:Alignment.topCenter,end:Alignment.bottomCenter,
          colors:[color.withValues(alpha:.02),color.withValues(alpha:.12),color],
          stops:const [0,.48,1],
        ))),
      ]),
    )));
  }
}
