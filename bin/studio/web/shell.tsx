import {useEffect, useLayoutEffect, useRef, useState, type ReactNode} from 'react'
import {Controls} from './controls.tsx'
import {section, sections, type Screen} from './view.ts'
import brand from './brand.svg'
import './theme.css'
import './shell.css'

function read(key:string) {
  try { return localStorage.getItem('botboard.'+key) }
  catch { return null }
}
function remember(key:string,value:string) {
  try { localStorage.setItem('botboard.'+key,value) }
  catch { /* Preferences still work in memory when storage is unavailable. */ }
}
function useTheme() {
  const [choice,setChoice]=useState(()=>read('theme'))
  const [system,setSystem]=useState(()=>matchMedia('(prefers-color-scheme: dark)').matches)
  useEffect(()=>{
    const media=matchMedia('(prefers-color-scheme: dark)')
    const change=()=>setSystem(media.matches)
    media.addEventListener('change',change)
    return ()=>media.removeEventListener('change',change)
  },[])
  const dark=choice==='dark' || (choice!=='light' && system)
  useLayoutEffect(()=>{document.documentElement.dataset.theme=dark?'dark':'light'},[dark])
  return {dark,toggle:()=>{const next=dark?'light':'dark';setChoice(next);remember('theme',next)}}
}
const paths:Record<string,string>={
  Map:'M3 3h7v7H3zM14 14h7v7h-7zM10 6h7v8M6 10v7h8',
  Agents:'M4 7h16v12H4zM12 3v4m-4 5v2m8-2v2M2 11v4m20-4v4',
  Cards:'M3 4h18v16H3zM9 4v16M15 4v16M5 8h2m4 4h2m4-4h2',
  Reviews:'M5 3h14v18H5zM8 8l2 2 5-5M8 15h8',
  Specs:'M5 3h10l4 4v14H5zM15 3v5h4M8 12h8M8 16h6',
  Decisions:'M12 3v18M5 7h14M5 7l-3 6h6zM19 7l-3 6h6zM8 21h8',
  History:'M3 10a9 9 0 1 1 1 8M3 3v7h7M12 7v5l4 2',
  Experiment:'M4 4h16M7 4v7l-3 7a2 2 0 0 0 2 3h12a2 2 0 0 0 2-3l-3-7V4M7 14h10',
  controls:'M3 7h8m4 0h6M3 17h3m4 0h11M11 4v6M7 14v6',
  moon:'M20 15a9 9 0 0 1-11-11 9 9 0 1 0 11 11Z',
  sun:'M12 2v2m0 16v2M2 12h2m16 0h2M5 5l2 2m10 10 2 2M5 19l2-2M17 7l2-2M16 12a4 4 0 1 1-8 0 4 4 0 0 1 8 0'
}
function Glyph({name}:{name:string}) {
  return <svg aria-hidden="true" width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round"><path d={paths[name]}/></svg>
}
function Navigation({view,send}:Screen) {
  const active=section(view.query)
  const pages=[{name:'Map',query:'',prefix:''},...sections]
  return <nav id="studio-navigation" aria-label="Workspace">{pages.map(page=>
    <button key={page.name} title={page.name} aria-label={page.name}
      aria-current={(page.query?active?.query===page.query:!active && view.layout==='map')?'page':undefined}
      onClick={()=>page.query?send('search',undefined,page.query):send('context','')}>
      <Glyph name={page.name}/><span className="nav-label">{page.name}</span>
      {page.prefix && page.name!=='Experiment' && <span className="nav-count" aria-hidden="true">{view.items.filter(i=>i.id.startsWith(page.prefix)).length}</span>}
    </button>)}</nav>
}
type Props={screen:(Screen & {controls:boolean})|null,online:boolean,controls:boolean,
  toggleControls:()=>void,children:ReactNode}
function RailHandle({collapsed,change}:{collapsed:boolean,change:(value:boolean)=>void}) {
  const start=useRef<number|null>(null)
  const dragged=useRef(false)
  return <button className="sidebar-pull" title={collapsed?'Expand sidebar':'Collapse sidebar'}
    aria-label={collapsed?'Expand sidebar':'Collapse sidebar'} aria-expanded={!collapsed} aria-controls="studio-navigation"
    onPointerDown={event=>{
      if(event.button!==0) return
      start.current=event.clientX
      dragged.current=false
      event.currentTarget.setPointerCapture(event.pointerId)
    }}
    onPointerUp={event=>{
      if(start.current===null) return
      const distance=event.clientX-start.current
      start.current=null
      if(Math.abs(distance)>24){dragged.current=true;change(distance<0)}
    }}
    onPointerCancel={()=>{start.current=null;dragged.current=false}}
    onClick={()=>{if(!dragged.current) change(!collapsed);dragged.current=false}}>
    <span><svg aria-hidden="true" width="12" height="32" viewBox="0 0 12 32" fill="none" stroke="currentColor">
      <path d={collapsed?'M4 12l4 4-4 4':'M8 12l-4 4 4 4'}/>
    </svg></span>
  </button>
}
function Sidebar({screen,online,controls,toggleControls,collapsed,change}:Omit<Props,'children'> & {collapsed:boolean,change:(value:boolean)=>void}) {
  const {dark,toggle:theme}=useTheme()
  return <aside className="studio-sidebar">
    <div className="sidebar-scroll">
    <div className="studio-brand"><img src={brand} alt=""/><b className="nav-label">BotBoard<span>Studio</span></b>
    </div>
    <div className="sidebar-project" title={screen?.view.project}>
      <svg className="project-icon" aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor"><path d="M3 5h7l2 3h9v12H3zM3 5V3h7l2 2h9v3"/></svg>
      <span className="sr">{online?"Connected":"Disconnected"}</span>
      <div className="nav-label"><strong>{screen?.view.project??'Connecting…'}</strong><code>{screen?.view.commit.slice(0,8)}</code></div>
    </div>
    {screen && <Navigation {...screen}/>}
    <div className="sidebar-settings">
      <button title="Controls" aria-label="Controls" aria-pressed={controls} onClick={toggleControls}><Glyph name="controls"/><span className="nav-label">Controls</span></button>
      <button title={dark?'Switch to light mode':'Switch to dark mode'} aria-label={dark?'Switch to light mode':'Switch to dark mode'} onClick={theme}>
        <Glyph name={dark?'sun':'moon'}/><span className="nav-label">{dark?'Light mode':'Dark mode'}</span>
      </button>
    </div>
    </div>
    <RailHandle collapsed={collapsed} change={change}/>
  </aside>
}
export function Shell({screen,children,...props}:Props) {
  const [collapsed,setCollapsed]=useState(()=>read('sidebar')==='collapsed' || (read('sidebar')===null && window.innerWidth<=720))
  const change=(value:boolean)=>{remember('sidebar',value?'collapsed':'expanded');setCollapsed(value)}
  const title=screen ? section(screen.view.query)?.name ?? (screen.view.query?'Search':'Map') : 'Studio'
  return <div className={'studio-shell'+(collapsed?' sidebar-collapsed':'')}>
    <a className="skip-link" href="#studio-content">Skip to content</a>
    <Sidebar {...props} screen={screen} collapsed={collapsed} change={change}/>
    <div className="studio-body">
      <header className="studio-header"><h1>{title}</h1>{screen && <Controls key={screen.view.query} {...screen}/>}</header>
      <main id="studio-content" tabIndex={-1}>{children}</main>
    </div>
  </div>
}
