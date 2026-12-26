import Foundation

/// What the phone shows; sent as JSON once a second and after every command.
struct RemoteState: Codable, Equatable {
    var title: String
    /// CSS color of the draft.
    var color: String
    /// The draft's mascot as PNG, base64: eyes open, eyes closed.
    var mascot: [String]
    /// idle, countdown, running, paused or finished
    var phase: String
    /// Seconds.
    var left: Int
    /// 0…1
    var progress: Double
    var wpm: Int
    var size: Int
    var mirror: Bool
}

/// The phone's page: the stage of the Mac window with the draft's color and mascot, and the
/// controls on a white sheet under it, where the thumb is.
enum RemotePage {
    static let html = template.replacingOccurrences(of: "%DEVICE%", with: Device.name)

    private static let template = """
    <!doctype html><html lang="en"><head><meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
    <meta name="theme-color" content="#F6F3EE"><title>iSay Remote</title>
    <style>
    *{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
    :root{--ink:#2A2233;--sheet:#FFFEFC;--paper:#F6F3EE;--stage:#F6F3EE}
    html,body{height:100%;margin:0}
    body{background:var(--sheet);color:var(--ink);font:15px/1.4 ui-monospace,"SF Mono",Menlo,monospace;
      display:flex;flex-direction:column;height:100dvh;overflow:hidden;-webkit-user-select:none;user-select:none}
    #stage{flex:1;min-height:0;background:var(--stage);display:flex;flex-direction:column;
      padding:max(22px,env(safe-area-inset-top)) 26px 0}
    h1{font-size:23px;line-height:1.2;margin:0;font-weight:700;overflow:hidden;overflow-wrap:anywhere;
      display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:3;flex:none}
    #sub{margin:7px 0 0;flex:none;font-variant-numeric:tabular-nums}
    #figure{flex:1;min-height:0;margin-top:12px;background:center bottom/contain no-repeat;image-rendering:pixelated;
      max-height:300px;margin-top:auto}
    #sheet{flex:none;padding:22px 22px max(22px,env(safe-area-inset-bottom));transition:opacity .2s}
    .off #sheet{opacity:.35}
    #bar{display:flex;gap:3px;height:8px}
    #bar i{flex:1;background:currentColor;opacity:.18}
    #bar i.on{opacity:1}
    button{border:0;background:var(--paper);color:inherit;font:inherit;padding:0;border-radius:32px;height:64px;
      display:flex;align-items:center;justify-content:center;gap:10px;touch-action:manipulation;transition:transform .12s,opacity .12s}
    button:active{transform:scale(.97);opacity:.8}
    button:focus-visible{outline:2px solid var(--ink);outline-offset:2px}
    svg{width:18px;height:18px;fill:currentColor;flex:none}
    #main{display:grid;grid-template-columns:64px 1fr 64px;gap:10px;margin:20px 0 14px}
    #play{background:var(--ink);color:#fff;font-size:18px;font-weight:600}
    .two{display:grid;grid-template-columns:1fr 1fr;gap:10px}
    .step{display:flex;align-items:center;justify-content:space-between;background:var(--paper);border-radius:27px;height:54px}
    .step button{width:46px;height:54px;font-size:21px;background:none}
    .step span{font-size:14px;font-weight:600;white-space:nowrap;font-variant-numeric:tabular-nums}
    #more{margin-top:8px}
    #more button{height:46px;background:none;font-size:14px}
    #mirror[aria-pressed=true]{background:var(--stage)}
    @media (orientation:landscape) and (max-height:500px){
      body{flex-direction:row}#stage{flex:1}#sheet{flex:1.4;align-self:center;padding-right:max(22px,env(safe-area-inset-right))}
      #stage{padding-left:max(26px,env(safe-area-inset-left))}h1{font-size:18px}}
    @media (prefers-reduced-motion:reduce){*{transition:none!important}}
    </style></head><body>
    <div id="stage"><h1 id="title"></h1><p id="sub" role="status">Connecting…</p><div id="figure"></div></div>
    <div id="sheet">
    <div id="bar"></div>
    <div id="main">
    <button data-c="back" aria-label="Back"><svg viewBox="0 0 16 16"><path d="M8 2l6 6-1.5 1.5L9 6v8H7V6L3.500 9.500 2 8z"/></svg></button>
    <button id="play" data-c="toggle"></button>
    <button data-c="forward" aria-label="Forward"><svg viewBox="0 0 16 16"><path d="M8 14l6-6-1.5-1.5L9 10V2H7v8L3.500 6.500 2 8z"/></svg></button>
    </div>
    <div class="two">
    <div class="step"><button data-c="slower" aria-label="Slower">−</button><span id="wpm"></span><button data-c="faster" aria-label="Faster">+</button></div>
    <div class="step"><button data-c="smaller" aria-label="Smaller text">−</button><span id="size"></span><button data-c="bigger" aria-label="Larger text">+</button></div>
    </div>
    <div class="two" id="more"><button data-c="restart">Restart</button><button data-c="mirror" id="mirror">Mirror</button></div>
    </div>
    <script>
    const $=id=>document.getElementById(id), figure=$('figure'), bar=$('bar');
    bar.innerHTML='<i></i>'.repeat(28);
    const play='<svg viewBox="0 0 16 16"><path d="M3 1.500v13l11-6.500z"/></svg>',
          pause='<svg viewBox="0 0 16 16"><path d="M2.500 2h4v12h-4zM9.500 2h4v12h-4z"/></svg>';
    const names={running:'Pause',countdown:'Skip 3-2-1',finished:'Again'};
    let look='', button='', eyes=[], sent=0, shown=0, misses=0;

    function show(s){
      document.body.classList.remove('off');
      $('title').textContent=s.title;
      $('sub').textContent=Math.floor(s.left/60)+':'+String(s.left%60).padStart(2,'0')+' left';
      if(look!==s.color+s.mascot[0]){
        look=s.color+s.mascot[0];
        document.documentElement.style.setProperty('--stage',s.color);
        document.querySelector('meta[name=theme-color]').content=s.color;
        eyes=s.mascot.map(p=>'url(data:image/png;base64,'+p+')');
        figure.style.backgroundImage=eyes[0]||'';
      }
      [...bar.children].forEach((e,i)=>e.classList.toggle('on',i<Math.round(s.progress*bar.children.length)));
      if(button!==s.phase){button=s.phase;$('play').innerHTML=(s.phase==='running'?pause:play)+(names[s.phase]||'Play')}
      $('wpm').textContent=s.wpm+' wpm'; $('size').textContent=s.size+' pt';
      $('mirror').setAttribute('aria-pressed',s.mirror);
    }
    function lost(){
      document.body.classList.add('off');
      $('sub').textContent='Can’t reach the %DEVICE%. If you closed the teleprompter, start it and scan the new code.';
    }
    async function call(path){
      const n=++sent, c=new AbortController(), t=setTimeout(()=>c.abort(),2500);
      try{
        const r=await fetch(path,{cache:'no-store',signal:c.signal});
        if(!r.ok)throw 0;
        const s=await r.json();
        misses=0;
        if(n>shown){shown=n;show(s)}   // a late answer never overwrites a newer one
      }catch(e){if(++misses>1||path!=='state')lost()}
      clearTimeout(t);
    }
    document.querySelectorAll('button').forEach(b=>b.addEventListener('click',()=>call('cmd/'+b.dataset.c)));
    async function poll(){if(!document.hidden)await call('state');setTimeout(poll,1000)}
    poll();
    if(!matchMedia('(prefers-reduced-motion:reduce)').matches)setInterval(()=>{
      if(eyes.length<2)return;
      figure.style.backgroundImage=eyes[1];setTimeout(()=>figure.style.backgroundImage=eyes[0],150);
    },3700);
    </script></body></html>
    """
}
