let css = {|
.project{margin-top:20px}.project-head h2{max-width:100%;min-width:0;overflow-wrap:anywhere;font:24px system-ui,sans-serif;font-weight:650}.notice{margin:14px 0;padding:9px 12px}header{padding-bottom:12px}main{padding-top:20px}
[role=tablist]{display:flex;gap:4px;overflow-x:auto;border-bottom:1px solid var(--line);margin-top:20px;padding:0 0 8px}
[role=tab]{font:13px system-ui,sans-serif;border:0;background:transparent;color:var(--muted);padding:10px 15px;white-space:nowrap;border-radius:5px;cursor:pointer}
[role=tab][aria-selected=true]{background:var(--ink);color:white}:focus-visible{outline:3px solid var(--blue);outline-offset:3px}
.panel{padding-top:18px}.panel>h3{font-size:16px;margin:0 0 18px}[hidden]{display:none!important}
.surface-map{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(260px,100%),1fr));gap:16px}.surface{background:#fffefb;border:1px solid var(--line);border-top:3px solid var(--blue);padding:18px;min-width:0}.surface h4{overflow-wrap:anywhere;margin:0;font-size:18px}.surface p{font-size:12px;overflow-wrap:anywhere}.connection{color:var(--muted);font-size:12px;margin-top:12px}
aside{background:#e9edf7;padding:16px;margin-top:22px;font-size:13px}.flow{display:flex;align-items:center;gap:12px;flex-wrap:wrap;margin:8px 0 24px}.flow span{padding:12px;background:#eeeee8;flex:1;min-width:110px;font-size:13px}.flow small{color:var(--muted)}pre{white-space:pre-wrap;overflow-wrap:anywhere;font-size:12px}.project-head{flex-wrap:wrap}.panel p{overflow-wrap:anywhere}
@media(max-width:600px){.table table{min-width:640px}.table td,.table th{min-width:100px}.table th{white-space:nowrap}.table::before{content:"Scroll horizontally to inspect all columns";display:block;color:var(--muted);font-size:11px;margin-bottom:8px}.flow{flex-direction:column;align-items:stretch}.flow b{align-self:center;transform:rotate(90deg)}}
@media print{[role=tablist]{display:none}.panel[hidden]{display:block!important}.panel{break-before:auto}.panel>h3{border-top:1px solid #aaa;padding-top:14px}}
|}
let script = {|document.querySelectorAll('[role="tablist"]').forEach(list=>{
 const tabs=[...list.querySelectorAll('[role="tab"]')];
 function activate(tab,focus=false){tabs.forEach(t=>{const on=t===tab;t.setAttribute('aria-selected',String(on));t.tabIndex=on?0:-1;document.getElementById(t.getAttribute('aria-controls')).hidden=!on;});if(focus)tab.focus();}
 tabs.forEach((tab,i)=>{tab.addEventListener('click',()=>{activate(tab);history.replaceState(null,'','#'+tab.id);});tab.addEventListener('keydown',e=>{let n;if(e.key==='ArrowRight')n=(i+1)%tabs.length;else if(e.key==='ArrowLeft')n=(i+tabs.length-1)%tabs.length;else if(e.key==='Home')n=0;else if(e.key==='End')n=tabs.length-1;else return;e.preventDefault();activate(tabs[n],true);});});
 function fromHash(){const match=tabs.find(t=>'#'+t.id===location.hash);if(match)activate(match);}
 activate(tabs[0]);fromHash();window.addEventListener('hashchange',fromHash);
});|}
