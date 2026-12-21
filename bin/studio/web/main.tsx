import { Intake, Kanban, Drawer } from "./cards.tsx"
import {lazy, Suspense, useRef} from "react"
const Reader = lazy(()=>import("./reader.tsx").then(m=>({default:m.SourceReader})))
import { recordSection, section, selected, work } from "./view.ts"
import { useState } from 'react'
import { createRoot } from 'react-dom/client'
import { useSession } from './client.ts'
import { Controls, Sections, Records, ReviewStack } from './controls.tsx'
import { Graph } from './map.tsx'
import { Inspector, Detail, List } from './inspector.tsx'
import './style.css'

const preference = 'botboard.controls'
function remembered(){
  try { return localStorage.getItem(preference) === 'on' }
  catch { return false }
}

function App() {
  const {view,online,send,busy,error,createCard}=useSession()
  const [controls,setControls] = useState(remembered)
  const screen = view && {view,send,controls}
  const Display = view?.mode==='search' || view?.layout==='list' ? List :
    view?.layout==='detail' ? Detail : Graph
  const record=view && selected(view)
  const review=record && /^(commit|spec|decision)\//.test(record.id) && (view?.reader ?
    view.reader.sha===record.id.split('/')[1] :
    section(view?.query??'')===work(record) && view?.layout==='list')
  const board=screen && !screen.view.reader && section(screen.view.query)?.query==='@cards'
  const agents=screen && !screen.view.reader && section(screen.view.query)?.query==='@agents' && Display===List
  const records=screen && recordSection(screen.view.query)
  const reviews=screen && section(screen.view.query)?.query==='@reviews' && Display===List
  const index=records && Display===List && !review && !view?.reader
  const roster=useRef<HTMLDivElement>(null)
  const warning = !online ? 'Reconnecting to Studio. Commands paused.' : error || ''
  function toggle(){
    setControls(!controls)
    try { localStorage.setItem(preference,controls?'off':'on') }
    catch { /* A private window can keep this setting in memory. */ }
  }
  return <Intake view={view} createCard={createCard}>
    <header>
      <b><span>BotBoard Studio</span></b>
      <span className={online?'online':'offline'} title={online?'Connected':'Disconnected'}>
        <span className="sr">{online?'Connected':'Disconnected'}</span>
      </span>
      {screen && <Sections {...screen}/>}
      <button className="toggle" aria-label="Controls" title="Controls" aria-pressed={controls} onClick={toggle}>
        <svg width="18" height="18" fill="none" stroke="currentColor" strokeWidth="1.7" viewBox="0 0 24 24">
          <path d="M2 7h5m5 0h10M2 17h10m5 0h5"/><circle cx="9.5" cy="7" r="2.5"/><circle cx="14.5" cy="17" r="2.5"/>
        </svg><span>Controls</span>
      </button>
      {screen && <Controls key={screen.view.query} {...screen}/>}
    </header>
    <main>
      {view?.mapWarning && <section className="schematic-warning" role="alert">
        <strong>Schematic needs attention</strong>
        <p>{view.mapWarning}</p>
        <p>Fix the reported map, then commit it to refresh Studio.</p>
      </section>}
      <div role="status" className={warning||view?.mode==='suggest'?'notice':'sr'}>{warning||view?.message}</div>
      {screen && board && <Kanban {...screen} busy={busy||!online} warning={warning}><Inspector {...screen}/></Kanban>}
      {screen && agents && <div className="agents" ref={roster} inert={busy||!online}>
        <List {...screen}/>
        <Drawer kind="agent" board={roster} screen={{...screen,busy:busy||!online,warning,children:<Inspector {...screen}/>}}/>
      </div>}
      {screen && records && <Records key={records.query} {...screen} group={records}
        visible={Boolean(index)} busy={busy||!online}/>}
      {screen && !board && !agents && !index && <div className={review ? "review-space" : screen.view.reader ? "workspace reading" : section(screen.view.query) ? "workspace browsing" : "workspace"} inert={!online||busy}>
        {review || screen.view.reader ? <Suspense fallback={<p>Loading reader…</p>}><Reader {...screen}/></Suspense> : reviews ? <ReviewStack {...screen}/> : <Display {...screen}/>}
        {!review && <Inspector {...screen} controls={controls && !screen.view.reader}/>}
      </div>}
    </main>
  </Intake>
}

const root=document.getElementById('root')
if(root) createRoot(root).render(<App/>)
