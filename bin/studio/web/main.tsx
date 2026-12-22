import {Intake, Kanban, Drawer} from './cards.tsx'
import {lazy, Suspense, useRef, useState} from 'react'
import {createRoot} from 'react-dom/client'
import {recordSection, section, selected, work, type Screen} from './view.ts'
import {useSession} from './client.ts'
import {ReviewStack} from './controls.tsx'
import {Graph} from './map.tsx'
import {Inspector, Detail, List} from './inspector.tsx'
import './style.css'
import {Shell} from './shell.tsx'
import {Records} from './records.tsx'
import {Experiment} from './experiment.tsx'

const Reader=lazy(()=>import('./reader.tsx').then(m=>({default:m.SourceReader})))
const preference='botboard.controls'
function remembered() {
  try { return localStorage.getItem(preference)==='on' }
  catch { return false }
}
type WorkspaceProps=Screen & {controls:boolean,busy:boolean,warning:string}
function Workspace({busy,warning,...screen}:WorkspaceProps) {
  const {view,controls}=screen
  const roster=useRef<HTMLDivElement>(null)
  const Display=view.mode==='search' || view.layout==='list' ? List : view.layout==='detail' ? Detail : Graph
  const group=section(view.query), record=selected(view), records=recordSection(view.query)
  if(group?.query==='@experiment') return <Experiment/>
  const review=record && /^(commit|spec|decision)\//.test(record.id) && (view.reader ?
    view.reader.sha===record.id.split('/')[1] : group===work(record) && view.layout==='list')
  if(!view.reader && group?.query==='@cards')
    return <Kanban {...screen} busy={busy} warning={warning}><Inspector {...screen}/></Kanban>
  if(!view.reader && group?.query==='@agents' && Display===List)
    return <div className="agents" ref={roster} inert={busy}>
      <List {...screen}/><Drawer kind="agent" board={roster} screen={{...screen,busy,warning,children:<Inspector {...screen}/>}}/>
    </div>
  const reader=(review || view.reader) && <Suspense fallback={<p>Loading reader…</p>}><Reader {...screen}/></Suspense>
  if(records) return <Records key={records.query} {...screen} group={records} visible={!reader} busy={busy}>{reader}</Records>
  return <div className={review?'review-space':view.reader?'workspace reading':group?'workspace browsing':'workspace'} inert={busy}>
    {reader || (group?.query==='@reviews' && Display===List ? <ReviewStack {...screen}/> : <Display {...screen}/>)}
    {!review && <Inspector {...screen} controls={controls && !view.reader}/>}
  </div>
}
function App() {
  const {view,online,send,busy,error,createCard}=useSession()
  const [controls,setControls]=useState(remembered)
  const screen=view ? {view,send,controls} : null
  const warning=!online?'Reconnecting to Studio. Commands paused.':error||''
  function toggle() {
    setControls(!controls)
    try {localStorage.setItem(preference,controls?'off':'on')}
    catch { /* A private window can keep this setting in memory. */ }
  }
  return <Intake view={view} createCard={createCard}>
    <Shell screen={screen} online={online} controls={controls} toggleControls={toggle}>
      {view?.mapWarning && <section className="schematic-warning" role="alert">
        <strong>Schematic needs attention</strong><p>{view.mapWarning}</p>
        <p>Fix the reported map, then commit it to refresh Studio.</p>
      </section>}
      <div role="status" className={warning||view?.mode==='suggest'?'notice':'sr'}>{warning||view?.message}</div>
      {screen && <Workspace {...screen} busy={busy||!online} warning={warning}/>}
    </Shell>
  </Intake>
}
const root=document.getElementById('root')
if(root) createRoot(root).render(<App/>)
