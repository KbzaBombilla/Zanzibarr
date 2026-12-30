import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../player/media_preferences.dart';
import 'account_service.dart';

class ProfileSync {
  ProfileSync._();
  static final shared=ProfileSync._();
  final service=AccountService();
  final changes=ValueNotifier<int>(0);
  final _running=<String,Future<void>>{};
  final _last=<String,DateTime>{};
  static final _cloud=RegExp(r'(?:^|/)marea_cloud/[a-f0-9]{64}/files/[a-f0-9]{64}\.nzb$');
  static final _favorite=RegExp(r'^favorite:(?:tmdb:\d+|series:(?:tmdb:\d+|title:[^\x00-\x1f]{1,250}))$');
  static const kinds=['progress','watched','favorite'];
  String _hash(Object? v)=>sha256.convert(utf8.encode(jsonEncode(v))).toString();
  String _scope(AccountProfile p)=>_hash([p.session.endpoint.origin,p.id]);
  String? _portable(String path)=>_cloud.firstMatch(path.replaceAll('\\','/'))?.group(0)?.replaceFirst(RegExp(r'^/'),'');
  Future<AccountProfile?> profile()=>service.activeProfile();
  Future<File> _file(AccountProfile p,String kind) async {
    final root=await getApplicationSupportDirectory();
    final dir=Directory(root.path+'/marea_profiles/'+_scope(p));
    dir.createSync(recursive:true);
    return File(dir.path+'/$kind.json');
  }
  Map<String,dynamic> _load(File file)=>file.existsSync()
      ? jsonDecode(file.readAsStringSync()) as Map<String,dynamic>
      : {'entries':<String,dynamic>{},'pending':<String,dynamic>{},'versions':<String,dynamic>{}};
  Map<String,dynamic> _map(Map<String,dynamic> state,String key)=>Map<String,dynamic>.from(state[key] as Map);
  void _save(File file,Map<String,dynamic> state) {
    final tmp=File(file.path+'.tmp');
    tmp.writeAsStringSync(jsonEncode(state),flush:true);
    tmp.renameSync(file.path);
  }
  Map<String,dynamic>? _envelope(String kind,Object? raw) {
    if(kind=='favorite') {
      if(raw is! String) return null;
      var id=raw;
      if(raw.startsWith('favorite:movie:')) {
        final path=_portable(raw.substring('favorite:movie:'.length));
        if(path==null) return null;
        id='favorite:movie:$path';
      } else if(!_favorite.hasMatch(raw)) {return null;}
      return {'id':id,'entryKey':null,'data':true};
    }
    if(raw is! Map || raw['nzbPath'] is! String) return null;
    final id=_portable(raw['nzbPath'] as String), entry=raw['entryKey'], title=raw['title'];
    final updated=raw[kind=='watched'?'watchedAtMs':'updatedAtMs'];
    if(id==null || title is! String || title.length>512 || updated is! int ||
        (entry!=null && (entry is! String || entry.length>512))) return null;
    final data=<String,dynamic>{'title':title,'updatedAtMs':updated};
    if(kind=='progress') {
      final pos=raw['positionSeconds'],dur=raw['durationSeconds'];
      if(pos is! num || dur is! num || !pos.isFinite || !dur.isFinite || pos<0 || dur<pos || dur>86400) return null;
      data.addAll({'positionSeconds':pos,'durationSeconds':dur});
    }
    return {'id':id,'entryKey':entry,'data':data};
  }
  String _key(Map v)=>_hash([v['id'],v['entryKey']]);
  Object? _raw(String kind,Map v,String root) {
    final id=v['id'],data=v['data'];
    if(id is! String || data==null) return null;
    if(kind=='favorite') {
      if(data!=true) return null;
      if(_favorite.hasMatch(id)) return id;
      if(!id.startsWith('favorite:movie:')) return null;
      final path=id.substring('favorite:movie:'.length);
      return _portable(path)==path?'favorite:movie:$root/$path':null;
    }
    if(_portable(id)!=id || data is! Map) return null;
    return <String,dynamic>{'nzbPath':'$root/$id',if(v['entryKey']!=null)'entryKey':v['entryKey'],
      'title':data['title'],
      if(kind=='watched') 'watchedAtMs':data['updatedAtMs'] else ...{
        'updatedAtMs':data['updatedAtMs'],'positionSeconds':data['positionSeconds'],'durationSeconds':data['durationSeconds'],
      }};
  }
  void _schedule(AccountProfile p,String kind,{bool urgent=false}) {
    final key=_scope(p)+':'+kind;
    if(_running.containsKey(key)) return;
    if(!urgent && DateTime.now().difference(_last[key]??DateTime.fromMillisecondsSinceEpoch(0)).inSeconds<30) return;
    unawaited(_sync(p,kind).catchError((Object _){}));
  }
  Future<List<dynamic>> read(AccountProfile p,String kind) async {
    final file=await _file(p,kind);
    final root=(await getApplicationSupportDirectory()).path;
    final entries=_map(_load(file),'entries'), result=<dynamic>[];
    for(final item in entries.entries) {
      final value=item.key.startsWith('local:')?item.value:_raw(kind,item.value as Map,root);
      if(value!=null) result.add(value);
    }
    if(kind!='favorite') {
      final stamp=kind=='watched'?'watchedAtMs':'updatedAtMs';
      result.sort((a,b)=>((b as Map)[stamp] as num).compareTo((a as Map)[stamp] as num));
    }
    _schedule(p,kind);
    return result;
  }
  Future<void> write(AccountProfile p,String kind,List<dynamic> items,{List<dynamic>? baseline}) async {
    final file=await _file(p,kind);
    final state=_load(file), previous=_map(state,'entries'),pending=_map(state,'pending'),next=<String,dynamic>{};
    final original=<String,dynamic>{};
    String identity(dynamic item) { final e=_envelope(kind,item); return e!=null?_key(e):'local:'+_hash(item is Map ? [item['nzbPath'],item['entryKey']]:item); }
    if(baseline!=null) { for(final item in baseline) {original[identity(item)]=_envelope(kind,item)??item;} }
    for(final item in items) {
      final envelope=_envelope(kind,item);
      if(envelope!=null) {
        final key=_key(envelope);
        next[key]=envelope;
        if(jsonEncode((baseline==null?previous:original)[key])!=jsonEncode(envelope)) pending[key]=envelope;
        else if(baseline!=null) { if(previous.containsKey(key)) next[key]=previous[key]; else next.remove(key); }
      } else {
        final identity=item is Map ? [item['nzbPath'],item['entryKey']]:item;
        next['local:'+_hash(identity)]=item;
      }
    }
    if(baseline!=null) { for(final key in previous.keys) { if(!original.containsKey(key)&&!next.containsKey(key)) next[key]=previous[key]; } }
    for(final key in previous.keys) {
      if(!key.startsWith('local:')&&!next.containsKey(key)) {
        pending[key]={...Map<String,dynamic>.from(previous[key] as Map),'data':null};
      }
    }
    _save(file,{'entries':next,'pending':pending,'versions':state['versions']});
    _schedule(p,kind,urgent:true);
  }
  Future<void> syncAll({bool throwErrors=false}) async {
    try {
      final p=await profile();
      if(p!=null) for(final kind in kinds){await _sync(p,kind);}
    } catch(_) {if(throwErrors) rethrow;}
  }
  Future<void> _sync(AccountProfile p,String kind) {
    final key=_scope(p)+':'+kind;
    return _running[key]??=_perform(p,kind).whenComplete((){
      _running.remove(key);_last[key]=DateTime.now();
    });
  }
  Future<void> _perform(AccountProfile p,String kind) async {
    final file=await _file(p,kind);
    final initial=_load(file),queued=_map(initial,'pending'),versions=_map(initial,'versions');
    final remote=<String,Map<String,dynamic>>{};
    String? cursor;
    do {
      final page=await service.syncPage(p,kind,cursor);
      for(final item in page['items'] as List) {
        if(item is Map<String,dynamic> && item['item_key'] is String && item['version'] is int &&
            item['value'] is Map && _key(item['value'] as Map)==item['item_key']) {
          remote[item['item_key'] as String]=item;
        }
      }
      final next=page['next'] as String?;
      if(next!=null&&next==cursor) throw const FormatException('Invalid sync cursor');
      cursor=next;
    }while(cursor!=null);
    final resolved=<String>{};
    for(final item in queued.entries.take(50)) {
      final actual=remote[item.key]?['version'] as int? ?? 0, expected=versions[item.key] as int? ?? 0;
      if(actual!=expected){resolved.add(item.key);continue;}
      try{
        final result=await service.syncWrite(p,kind,item.key,expected,Map<String,dynamic>.from(item.value as Map));
        remote[item.key]={'version':result['version'],'value':item.value};
        resolved.add(item.key);
      }on AccountRequestException catch(e){if(e.status!=409) rethrow;}
    }
    final latest=_load(file),entries=_map(latest,'entries'),pending=_map(latest,'pending'),currentVersions=_map(latest,'versions');
    final before=jsonEncode(entries);
    for(final item in remote.entries) {
      final key=item.key,v=item.value;
      final unchanged=jsonEncode(pending[key])==jsonEncode(queued[key]);
      if(pending.containsKey(key)&&(!unchanged||!resolved.contains(key))){
        if(!unchanged&&resolved.contains(key)) currentVersions[key]=v['version'];
        continue;
      }
      if(resolved.contains(key)) pending.remove(key);
      currentVersions[key]=v['version'];
      final envelope=Map<String,dynamic>.from(v['value'] as Map);
      if(envelope['data']==null){entries.remove(key);}else{entries[key]=envelope;}
    }
    _save(file,{'entries':entries,'pending':pending,'versions':currentVersions});
    if(before!=jsonEncode(entries)) changes.value++;
  }
}

/// Capture the profile for a complete read-modify-write.
class ProfilePlaybackStorage implements PlayerPreferenceStorage {
  ProfilePlaybackStorage._([this._fixed]);
  static final shared=ProfilePlaybackStorage._();
  final _CapturedProfile? _fixed;
  /// A native TV player keeps writing to the profile that started it.
  static Future<ProfilePlaybackStorage> captureActive() async =>
      ProfilePlaybackStorage._(_CapturedProfile(await shared._sync.profile()));
  final _guest=FlutterSecurePlayerPreferenceStorage();
  final _sync=ProfileSync.shared;
  static final _zoneKey=Object();
  Future<T> withScope<T>(Future<T> Function() task) async {
    final p=_fixed == null ? await _sync.profile() : _fixed.profile;
    return runZoned(task,zoneValues:{_zoneKey:_CapturedProfile(p)});
  }
  Future<AccountProfile?> _profile() async {
    final c=Zone.current[_zoneKey];
    if (c is _CapturedProfile) return c.profile;
    if (_fixed != null) return _fixed.profile;
    return _sync.profile();
  }
  String _kind(String key)=>key.contains('watched_episodes')?'watched':'progress';
  @override
  Future<String?> read(String key) async {
    final p=await _profile();
    if(p==null) return _guest.read(key);
    final entries=await _sync.read(p,_kind(key));
    final c=Zone.current[_zoneKey];
    if(c is _CapturedProfile) c.baseline=entries;
    return jsonEncode({'version':1,'entries':entries});
  }
  @override
  Future<void> write(String key,String value) async {
    final p=await _profile();
    if(p==null)return _guest.write(key,value);
    final c=Zone.current[_zoneKey];
    await _sync.write(p,_kind(key),(jsonDecode(value) as Map)['entries'] as List,baseline:c is _CapturedProfile?c.baseline:null);
  }
  @override
  Future<void> delete(String key) async {
    final p=await _profile();
    if(p==null)return _guest.delete(key);
    await _sync.write(p,_kind(key),[]);
  }
}
class _CapturedProfile {
  _CapturedProfile(this.profile);
  List<dynamic>? baseline;
  final AccountProfile? profile;
}
