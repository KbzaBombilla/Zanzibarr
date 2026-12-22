import 'package:flutter/material.dart';
import '../theme/marea_theme.dart';
import '../theme/holiday_effects.dart';
import 'welcome_posters.dart';

/// The profile identity is the server ID, never a display name.
class ProfileChoice {
  const ProfileChoice(this.id, this.name);
  final String id, name;
  static List<ProfileChoice> parse(Object? value) {
    if (value is! List) return [];
    final seen = <String>{};
    return [
      for (final p in value)
        if (p is Map && p['id'] is String && p['name'] is String &&
            (p['id'] as String).isNotEmpty &&
            (p['name'] as String).trim().isNotEmpty &&
            seen.add(p['id'] as String))
          ProfileChoice(p['id'] as String, p['name'] as String),
    ];
  }
}

/// Home-only action; no player or account credentials are exposed.
class ProfilePickerAccess extends InheritedWidget {
  const ProfilePickerAccess({super.key, required this.open, required super.child});
  final VoidCallback open;
  static VoidCallback? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ProfilePickerAccess>()?.open;
  @override
  bool updateShouldNotify(ProfilePickerAccess oldWidget) => oldWidget.open != open;
}

class ProfilePickerScreen extends StatefulWidget {
  const ProfilePickerScreen({super.key, required this.profiles,
    required this.onSelect, required this.onCreate, required this.onSwitchAccount,
    this.tv = false, this.artwork = true});
  final List<ProfileChoice> profiles;
  final Future<void> Function(String) onSelect, onCreate;
  final Future<void> Function() onSwitchAccount;
  final bool tv, artwork;
  @override
  State<ProfilePickerScreen> createState() => _ProfilePickerScreenState();
}

class _ProfilePickerScreenState extends State<ProfilePickerScreen> {
  bool _busy = false, _manage = false;
  String? _error;
  String _t(String es, String en) =>
      Localizations.localeOf(context).languageCode == 'es' ? es : en;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try { await action(); }
    catch (_) {
      if (mounted) setState(() => _error = _t(
        'No se pudo completar la operación. Revisa la conexión e inténtalo de nuevo.',
        'Unable to complete the operation. Check your connection and try again.'));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _add() async {
    if (_busy || widget.profiles.length >= 8) return;
    final form = GlobalKey<FormState>();
    String draft = '';
    final name = await showDialog<String>(context: context, builder: (dialog) =>
      AlertDialog(title: Text(_t('Añadir perfil', 'Add profile')),
        content: Form(key: form, child: TextFormField(autofocus: true,
          maxLength: 64, textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: _t('Nombre', 'Name')),
          onChanged: (v) => draft = v,
          validator: (v) => (v == null || v.trim().isEmpty ||
              RegExp(r'[\x00-\x1f\x7f]').hasMatch(v)) ? _t('Nombre no válido','Invalid name') : null)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: Text(_t('Cancelar','Cancel'))),
          FilledButton(onPressed: () { if (form.currentState!.validate()) Navigator.pop(dialog,draft.trim()); },
            child: Text(_t('Crear perfil','Create profile'))),
        ]));
    if (mounted && name != null) await _run(() => widget.onCreate(name));
  }

  Widget _avatar(ProfileChoice profile, double diameter, bool first) {
    final colors = [MareaColors.lagoon, MareaColors.coral, const Color(0xff9d91dc), const Color(0xffeac374)];
    final color = colors[profile.id.codeUnits.fold<int>(0,(a,b)=>a+b) % colors.length];
    final letter = String.fromCharCode(profile.name.trim().runes.first).toUpperCase();
    return SizedBox(width: diameter + 24, child: Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox.square(dimension: diameter, child: OutlinedButton(
        key: ValueKey('profile-${profile.id}'),
        autofocus: first && widget.tv,
        onPressed: _busy ? null : () => _run(() => widget.onSelect(profile.id)),
        style: OutlinedButton.styleFrom(shape: const CircleBorder(), padding: EdgeInsets.zero,
          backgroundColor: color.withValues(alpha:.21), foregroundColor: MareaColors.foam,
          side: BorderSide(color: color.withValues(alpha:.72), width: 2)),
        child: Text(letter, style: TextStyle(fontSize: diameter*.40, fontWeight: FontWeight.w700)),
      )),
      const SizedBox(height: 10),
      Text(profile.name, maxLines: 2, overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center, style: const TextStyle(color: MareaColors.foam,fontWeight: FontWeight.w700)),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final title = _manage ? _t('Gestionar perfiles','Manage profiles') :
        _t('¿Quién está viendo?','Who is watching?');
    return HolidayOverlay(child: Scaffold(backgroundColor: MareaColors.abyss,
      body: Stack(fit: StackFit.expand, children: [
        if (widget.artwork) Positioned.fill(child: IgnorePointer(child: Align(
          alignment: Alignment.topCenter,
          child: Opacity(opacity: .5, child: WelcomePosters(wide: widget.tv, height: MediaQuery.sizeOf(context).height * .68))),
        )),
        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Color(0x550B0F14), MareaColors.abyss, MareaColors.deepGlow],
          stops: [0,.48,1]))),
        SafeArea(child: LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 700;
          final diameter = wide ? 128.0 : (constraints.maxWidth < 360 ? 88.0 : 110.0);
          return SingleChildScrollView(padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: (constraints.maxHeight-48).clamp(0.0,double.infinity).toDouble()),
              child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 850),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const MareaMark(size: 50),
                  const Text('MAREA',style: TextStyle(color:MareaColors.foam,fontSize:24,fontWeight:FontWeight.w800,letterSpacing:2)),
                  const SizedBox(height: 38),
                  Text(title, textAlign: TextAlign.center, style: TextStyle(
                    color:MareaColors.foam,fontSize:wide?36:25,fontWeight:FontWeight.w800)),
                  const SizedBox(height: 24),
                  Wrap(alignment:WrapAlignment.center,spacing:wide?24:8,runSpacing:20,children:[
                    for(var i=0;i<widget.profiles.length;i++) _avatar(widget.profiles[i],diameter,i==0),
                    if (widget.profiles.length < 8) SizedBox(width:diameter+24,child:Column(children:[
                      SizedBox.square(dimension:diameter,child:OutlinedButton(
                        key:const ValueKey('add-profile'),onPressed:_busy?null:_add,
                        style:OutlinedButton.styleFrom(shape:const CircleBorder(),padding:EdgeInsets.zero,
                          side:const BorderSide(color:MareaColors.foam),foregroundColor:MareaColors.coral),
                        child:Icon(Icons.add_rounded,size:diameter*.40))),
                      const SizedBox(height:10),
                      Text(_t('Añadir perfil','Add profile'),textAlign:TextAlign.center,
                        style:const TextStyle(color:MareaColors.foam,fontWeight:FontWeight.w600)),
                    ])),
                  ]),
                  const SizedBox(height:24),
                  if (_busy) const LinearProgressIndicator(),
                  if (_error!=null) Padding(padding:const EdgeInsets.only(top:12),
                    child:Text(_error!,textAlign:TextAlign.center,style:const TextStyle(color:MareaColors.danger))),
                  if (_manage) Padding(padding:const EdgeInsets.only(bottom:12),
                    child:Text(_t('Perfiles de tu cuenta: ${widget.profiles.length}/8. Elige un perfil o añade otro.',
                      'Account profiles: ${widget.profiles.length}/8. Choose a profile or add another.'),
                      textAlign:TextAlign.center,style:const TextStyle(color:MareaColors.foam))),
                  TextButton(onPressed:_busy?null:()=>setState(()=>_manage=!_manage),
                    child:Text(_manage?_t('Volver','Back'):_t('Gestionar perfiles','Manage profiles'))),
                  TextButton(onPressed:_busy?null:()=>_run(widget.onSwitchAccount),
                    child:Text(_t('Usar otra cuenta','Use another account'),style:const TextStyle(color:Colors.white70))),
                  if (widget.artwork) const Padding(padding:EdgeInsets.only(top:4),
                    child:Text('TMDB',style:TextStyle(color:Colors.white54,fontSize:11))),
                ]),
              )),
            ));
        })),
      ]),
    ));
  }
}
