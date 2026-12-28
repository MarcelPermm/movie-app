import 'dart:convert';
import 'captions.dart';

/// Снимок текущей реплики. Никаких адресов, полных дорожек или команд от страницы.
class VideoCaption {
  final int ms;
  final bool ended;
  final String line;
  final bool seekable;
  const VideoCaption(this.ms, this.ended, this.line, {this.seekable = false});
  static VideoCaption? read(dynamic data) {
    if (data is String && data.length < 4096) {
      try {
        data = jsonDecode(data);
      } on FormatException {
        return null;
      }
    }
    if (data is! Map || data['ms'] is! int || data['text'] is! String) return null;
    final ms = data['ms'] as int;
    final line = data['text'] as String;
    if (ms < 0 || ms > 86400000 || line.length > 600) return null;
    return VideoCaption(ms, data['ended'] == true, cleanCaption(line), seekable: data['seekable'] == true);
  }
}

/// Запросы идут только при включённом обучении. Каждая страница читает только
/// собственный видимый плеер. В родительское окно передаётся одна строка.
/// Не меняем выбранную пользователем дорожку, не перехватываем запросы.
const captionScript = r'''
(()=>{
 if(window.__monkeyCues)return;
 const root=window===window.top;
 const channel="monkey-caption-v1";
 let lang='',latest=null,until=0,held=null,expiry=0;
 const children=()=>Array.from(document.querySelectorAll('iframe')).filter(f=>f.clientWidth>=150 && f.clientHeight>=80).slice(0,6);
 function release(){
   const v=held;held=null;
   if(v&&v.isConnected&&v.paused&&!v.ended)v.play().catch(()=>{});
 }
 function sample(language,hold){
   const videos=Array.from(document.querySelectorAll('video')).filter(v=>v.clientWidth>=150&&v.clientHeight>=80);
   videos.sort((a,b)=>b.clientWidth*b.clientHeight-a.clientWidth*a.clientHeight);
   const v=videos[0];
   if(!hold||held!==v)release();
   if(!v||!Number.isFinite(v.currentTime))return null;
   if(hold&&!v.paused&&!v.ended){held=v;v.pause();}
   if(held){clearTimeout(expiry);expiry=setTimeout(release,1800);}
   let text='';
   const tracks=Array.from(v.textTracks||[]).filter(t=>['subtitles','captions'].includes(t.kind)&&t.mode!=='disabled');
   const matches=t=>(t.language||'').toLowerCase().split(/[-_]/)[0]===language;
   const selected=tracks.find(matches)||tracks.find(t=>!t.language&&t.mode==='showing');
   if(selected){
     text=Array.from(selected.activeCues||[]).map(c=>c.text||'').join(' ');
   }
   if(!text&&!tracks.some(t=>t.mode==='showing'&&t.language&&!matches(t))){
     for(const selector of ['.jw-captions-text','.vjs-text-track-cue','.plyr__caption','.shaka-text-container','.dplayer-subtitle','.art-subtitle-line','.fp-captions','.clappr-closed-captions-plugin']){
       const nodes=Array.from(document.querySelectorAll(selector)).filter(n=>n.getClientRects().length&&getComputedStyle(n).visibility!=='hidden');
       text=nodes.map(n=>n.innerText).join(' ').trim();
       if(text)break;
     }
   }
   let seekable=false;
   if(Number.isFinite(v.duration)&&v.duration>=60&&v.currentTime>1&&v.currentTime<v.duration-2){
     for(let i=0;i<v.seekable.length;i++){
       if(v.currentTime>=v.seekable.start(i)&&v.currentTime<=v.seekable.end(i)){seekable=true;break;}
     }
   }
   return {ms:Math.round(v.currentTime*1000),ended:v.ended===true,text:text.slice(0,600),seekable};
 }
 function poll(language,hold){
   if(lang!==language){lang=language;latest=null;}
   if(!lang)release();
   for(const f of children()){
     f.contentWindow?.postMessage({channel,ask:true,language,hold},'*');
   }
   return lang?sample(lang,hold):null;
 }
 function send(result){
   if(result&&parentOrigin)window.parent.postMessage({channel,language:lang,result},parentOrigin);
 }
 let parentOrigin='';
 window.addEventListener('message',e=>{
   const d=e.data;
   if(!d||d.channel!==channel)return;
   if(d.ask){
     if(root||e.source!==window.parent||!['en','es',''].includes(d.language)||e.origin==='null')return;
     parentOrigin=e.origin;
     const r=poll(d.language,d.hold===true);
     if(r)send(r);
     return;
   }
   if(!lang||lang!==d.language||!d.result||!children().some(f=>f.contentWindow===e.source))return;
   const r=d.result;
   if(!Number.isSafeInteger(r.ms)||typeof r.text!=='string'||r.text.length>600)return;
   latest={ms:r.ms,text:r.text,ended:r.ended===true,seekable:r.seekable===true};
   until=Date.now()+1200;
   if(!root)send(latest);
 });
 window.__monkeyCues=(language,hold)=>{
   const local=poll(language,hold);
   return local||(Date.now()<until?latest:null);
 };
})();
''';
