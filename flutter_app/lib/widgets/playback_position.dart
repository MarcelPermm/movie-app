/// Optional per-view, in-memory handoff. Only a numeric playhead is passed
/// along visible frames. Never seek live media, advertisements or a player
/// that already restored its own position. A cross-origin web iframe without
/// the native bridge remains fully under the provider's control.
String positionScript(Duration? startAt) {
  final target = (startAt?.inMilliseconds ?? 0).clamp(0, 86400000);
  return '''
;(() => {
  const key='monkey-watch-position-v1', target=$target/1000;
  const visible=n=>n && n.clientWidth>=140 && n.clientHeight>=76 && getComputedStyle(n).visibility!=='hidden';
  let next=0, done=false, value=null;
  function send(ms){
    if(!Number.isSafeInteger(ms)||ms<0||ms>86400000)return;
    if(window===top)value=ms;
    else parent.postMessage({kind:key,ms},'*');
  }
  if(window===top)window.__monkeyPosition=()=>value;
  addEventListener('message',e=>{
    if(e.data?.kind!==key)return;
    const frame=Array.from(document.querySelectorAll('iframe')).find(f=>f.contentWindow===e.source&&visible(f));
    if(frame)send(e.data.ms);
  });
  document.addEventListener('timeupdate',e=>{
    const v=e.target;
    if(v.tagName!=='VIDEO'||!visible(v)||v.paused||v.seeking||v.readyState<2||!v.videoWidth||
        !Number.isFinite(v.duration)||v.duration<60||v.currentTime<=0)return;
    if(!done){
      if(target>1&&target<v.duration-2&&v.currentTime<4){
        if(!v.seekable.length)return;
        try{
          for(let i=0;i<v.seekable.length;i++){
            if(target>=v.seekable.start(i)&&target<=v.seekable.end(i)){
              v.currentTime=target;done=true;return;
            }
          }
        }catch(_){}
      }
      done=true;
    }
    if(Date.now()<next)return;
    next=Date.now()+1000;
    send(Math.round(v.currentTime*1000));
  },true);
})();
''';
}
