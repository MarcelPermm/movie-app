/// Apply an initial language once, after real playback starts. Do not change
/// subsequent choices in the player's own controls, including turning CC off.
const englishCaptionsScript = r'''
(() => {
  let done=false, opened=null, changed=false, attempts=0, next=0;
  const byId=id=>document.getElementById(id);
  function finish(){
    done=true;
    if(opened && (byId('mSubs')?.classList.contains('on') ||
      document.querySelector('#player .jw-menu.is-open .jw-panel.active select.jw-select'))) opened.click();
    opened=null;
  }
  function respect(e){
    if(e.isTrusted && (e.target.closest?.('#bSubs,#mSubs,#ccBtn,.jw-panel,select,[aria-label*=subtitle i]') ||
        e.key?.toLowerCase()==='c')) {done=true; opened=null}
  }
  document.addEventListener('pointerdown',respect,true);
  document.addEventListener('keydown',respect,true);
  document.addEventListener('change',respect,true);
  document.addEventListener('timeupdate', e=>{
    const v=e.target;
    if(done || v.tagName!=='VIDEO' || v.paused || v.seeking || v.readyState<2 ||
        v.currentTime<=0 || v.clientWidth<140 || v.clientHeight<76 ||
        !(v.duration>=60) || Date.now()<next) return;
    next=Date.now()+400;
    if(++attempts>18) return finish();
    const english=s=>/^(en|eng|english)(?:[-_ (]|$)/i.test((s||'').trim());
    const tracks=Array.from(v.textTracks).filter(t=>['captions','subtitles'].includes(t.kind));
    const en=tracks.find(t=>english(t.language)||english(t.label));
    if(en){
      for(const t of tracks) t.mode=t===en?'showing':'disabled';
      return finish();
    }
    const subs=byId('bSubs'), menu=byId('mSubs');
    if(subs?.matches('button.cb') && menu && !subs.closest('form,a')){
      if(!opened){opened=subs;subs.click();return}
      const option=Array.from(menu.querySelectorAll('button')).find(b=>/^English$/i.test(b.textContent.trim()));
      if(option && !option.closest('a,form')){
        if(!option.classList.contains('sel'))option.click();
        finish();
      }
      return;
    }
    const cc=byId('ccBtn');
    if(!cc?.matches('#player button.jw-btn') || cc.closest('form,a'))return;
    let sel=document.querySelector('#player select.jw-select');
    if(!sel && !opened){opened=cc;cc.click();return}
    if(!sel)return;
    const option=Array.from(sel.options).find(o=>english(o.value)||english(o.textContent));
    if(!option)return;
    if(sel.value!==option.value && !changed){
      changed=true;sel.value=option.value;sel.dispatchEvent(new Event('change',{bubbles:true}));return;
    }
    if(cc.classList.contains('active'))return finish();
    const rows=sel.closest('.jw-panel')?.querySelectorAll('.jw-row')||[];
    const item=Array.from(rows).find(r=>/\.srt|\.vtt/i.test(r.textContent) && !r.closest('a,form'));
    if(item){item.click();finish()}
  },true);
})();
''';

/// Only injected in a visible, user-requested diagnostic preview. No arbitrary
/// buttons, links, permissions, sign-in forms or challenges are activated.
const playbackProbeScript = r'''
(() => {
  const mute=e=>{if(e.target.tagName==='VIDEO' && !e.target.muted) e.target.muted=true};
  for(const type of ['loadstart','loadedmetadata','play','volumechange'])
    document.addEventListener(type,mute,true);
  let tries=0,clicked=false;
  const timer=setInterval(()=>{
    if(++tries>24){clearInterval(timer);return}
    if(innerWidth<140 || innerHeight<76)return;
    const v=Array.from(document.querySelectorAll('video')).find(v=>v.clientWidth>=140);
    if(v){
      if(!v.muted)v.muted=true;
      if(v.paused && !v.ended && v.currentSrc && !v.error) v.play().catch(()=>{});
    }
    if (!v && location.hostname==='www.2embed.cc' && [4,10,16].includes(tries)) {
      const box=document.querySelector('.playbtnx');
      if(box){
        const rect=box.getBoundingClientRect();
        const x=rect.left+rect.width/2, y=rect.top+rect.height/2;
        const target=document.elementFromPoint(x,y);
        if(target && box.contains(target) && !target.closest('a,form')){
          for(const type of ['pointerdown','mousedown','pointerup','mouseup','click'])
            target.dispatchEvent(new MouseEvent(type,{bubbles:true,clientX:x,clientY:y,button:0}));
        }
      }
    }
    if(clicked || v && !v.paused)return;
    const play=document.querySelector('button[aria-label="Play" i],button[title="Play" i],button.plyr__control--overlaid, .playbtnx, .jw-icon-display, .vjs-big-play-button');
    if(play && play.getClientRects().length && !play.closest('a,form')){
      clicked=true;
      play.click();
    }
  },600);
})();
''';
