import { useState, useRef, useLayoutEffect } from "react"
import { matches } from "../_build/default/core/browser/core/focus.js"
import type { Item } from '../schema.ts'
import "./reader.css"
import { commitInfo, recordPreview, recordOverview, section, sections, type RecordSection, type Screen } from './view.ts'

export function Controls({view,send,controls}:Screen & {controls:boolean}){
  const [draft,setDraft] = useState(section(view.query) ? "" : view.query)
  const group = section(draft)
  const count = draft.trim() && view.items.filter(i=>group ? i.id.startsWith(group.prefix) :
    matches(draft.trim(),[i.name,i.summary,i.id,i.kind,i.status,i.detail].join(" "))).length
  return <div className="controls">
    {controls && <button onClick={()=>send('back')}>Back</button>}
    {controls && <button onClick={()=>send('context','')}>Overview</button>}
    <form role="search" key={view.query} onSubmit={event=>{
      event.preventDefault()
      const text=new FormData(event.currentTarget).get('q')
      if(typeof text==='string' && text.trim()) send('search',undefined,text.trim())
    }}>
      <input name="q" aria-label="Search surfaces" type="search" placeholder="Search Studio…" maxLength={1024}
        value={draft} onChange={e=>setDraft(e.currentTarget.value)}/>
      <output aria-label="Match count">{count}</output>
      <button type="submit" aria-label="Search" title="Search"><svg width="16" height="16" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="2"><circle cx="8" cy="8" r="6"/><path d="M13 13L18 18"/></svg></button>
    </form>
  </div>
}

export function Sections({view,send}:Screen){
  const active=section(view.query)
  return <nav aria-label="Workspace">
    <button aria-pressed={!active && view.layout==='map'} onClick={()=>send('context','')}>Map</button>
    {sections.map(s=><button key={s.query} aria-pressed={active===s}
      onClick={()=>send('search',undefined,s.query)}>{s.name}</button>)}
  </nav>
}


const recorded=new Intl.DateTimeFormat('en-GB',{day:'numeric',month:'short',year:'numeric',
  hour:'2-digit',minute:'2-digit',timeZoneName:'short'})

export function CommitMeta({item}:{item:Item}){
  const {sha,date,author,agent}=commitInfo(item)
  return <dl className="commit-meta">
    <div><dt>SHA</dt><dd><code title={sha}>{sha.slice(0,8) || '—'}<span className="sr">{sha.slice(8)}</span></code></dd></div>
    <div><dt>Author</dt><dd>{author || '—'}</dd></div>
    <div><dt>Recorded</dt><dd>{date ?
      <time dateTime={date} title={date} aria-label={date}>{recorded.format(new Date(date))}</time> : '—'}</dd></div>
    <div><dt>Agent</dt><dd>{agent || '—'}</dd></div>
  </dl>
}

const shortDate=new Intl.DateTimeFormat('en-GB',{day:'numeric',month:'short',year:'numeric'})

function RecordList({items,view,send}:Screen & {items:Item[]}){
  const commits=new Map(view.items.filter(i=>i.id.startsWith('commit/')).map(i=>[i.id,i]))
  return <div className="choices">
    {items.map(item=>{
      const sha=item.id.split('/')[1]
      const {date,author,agent}=commitInfo(commits.get('commit/'+sha))
      return <button key={item.id} data-id={item.id} className="choice record-row"
        aria-pressed={view.selected===item.id} onClick={()=>send('show',item.id)}>
        <span className="record-copy">
          <strong>{item.name}</strong>
          <span className="record-preview">{recordPreview(item)}</span>
          <span className="record-byline">
            <code title={sha}>{sha.slice(0,8)}</code>
            {date && <time dateTime={date} title={date}>{shortDate.format(new Date(date))}</time>}
            <span>{agent && agent!=='—' ? agent : author}</span>
          </span>
        </span>
        <span aria-hidden="true">›</span>
      </button>
    })}
  </div>
}

export function ReviewStack({view,send}:Screen){
  const items=view.items.filter(item=>item.id.startsWith('review/'))
  const label=(status:string)=>status==='running'?'Pending':status==='passed'?'Ready':status==='failed'?'Failed':'Unknown'
  const icon=(status:string)=>status==='running'?<path d="M12 7v5l3 2m5-2a8 8 0 1 1-16 0 8 8 0 0 1 16 0Z"/>:
    status==='passed'?<path d="m5 12 4 4L19 6"/>:<path d="m6 6 12 12M18 6 6 18"/>
  return <section className="card review-stack">
    <div className="listhead"><h2>Reviews</h2><span>{items.length}</span></div>
    <p className="note">Short acknowledgements stay in the voice turn. Results and evidence collect here.</p>
    {!items.length?<p>No voice follow-ups yet.</p>:<div className="review-queue">
      {items.map(item=><button key={item.id} className="review-queue-item" data-state={item.status}
        data-id={item.id} aria-pressed={item.id===view.selected} onClick={()=>send('show',item.id)}>
        <span className="review-state"><svg aria-hidden="true" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">{icon(item.status)}</svg>{label(item.status)}</span>
        <span className="review-queue-copy"><strong>{item.name}</strong><span>{item.summary}</span></span>
        <span className="review-queue-arrow" aria-hidden="true">›</span>
      </button>)}
    </div>}
  </section>
}

type Overview=ReturnType<typeof recordOverview>
function Activity({trend,label}:{trend:Overview['trend'],label:string}){
  if(!trend) return <p>No dated records in this snapshot.</p>
  const {bars,peak,interval}=trend
  return <section className="record-activity">
    <div className="summary-title"><h3>{label} activity</h3><small>{interval} · UTC</small></div>
    <div className="plot">
      {bars.map(({value,label},i)=><div key={i} title={label+' · '+value}>
        <span className="sr">{label} · </span>{value}
        <div style={{height:(value/peak)*74+'%'}}/>
      </div>)}
    </div>
    <div className="axis"><span>{bars[0].label}</span>{bars.length>1 && <span>{bars.at(-1)?.label}</span>}</div>
  </section>
}

function OverviewPanel({model,filter,choose,group}:{model:Overview,filter:string,
  choose:(key:string)=>void,group:RecordSection}){
  const {items,metrics,categories,trend,heading}=model
  const noun=group.query==='@history'?'Commits':group.name
  return <aside className="card overview">
    <div className="metrics">
      {[[noun,items.length],...metrics].map(([label,value])=>
        <div key={label}><strong>{value}</strong><span>{label}</span></div>)}
    </div>
    {items.length ? <>
      <Activity label={group.label} trend={trend}/>
      <div className="summary-title"><h3>{heading}</h3>
        <small>{group.query==='@history'?'Commits touching each area':noun}</small></div>
      <div className="buckets">{categories.map(([key,rows])=>
        <button key={key} aria-pressed={key===filter} onClick={()=>choose(key)}>
          <span>{key}</span><span className="track"><span style={{width:100*rows.length/categories[0][1].length+'%'}}/></span>
          <b>{rows.length}</b>
          <svg aria-hidden="true" viewBox="0 0 20 20" width="17" height="17" stroke="currentColor" strokeWidth="1.7" fill="none">
            <path d={key===filter?'M3 10l5 5 9-10':'M7 5l5 5-5 5'}/>
          </svg>
        </button>)}</div>
    </>:<p>{group.note}</p>}
  </aside>
}

type RecordProps=Screen & {visible:boolean,busy:boolean,group:RecordSection}
export function Records({view,send,visible,busy,group}:RecordProps){
  const [filter,setFilter]=useState('')
  const list=useRef<HTMLElement>(null)
  const saved=useRef<{id:string,top:number,y:number}|null>(null)
  useLayoutEffect(()=>{
    const el=list.current, mark=saved.current
    if(!visible || busy || !el || !mark) return
    const row=Array.from(el.querySelectorAll<HTMLButtonElement>('[data-id]')).find(r=>r.dataset.id===mark.id)
    if(row){
      el.scrollTop=mark.top
      window.scrollTo(0,mark.y)
      row.focus({preventScroll:true})
      const r=row.getBoundingClientRect(), box=el.getBoundingClientRect()
      if(r.bottom<=box.top || r.top>=box.bottom) row.scrollIntoView({block:'nearest'})
    }
    saved.current=null
  },[visible,busy])
  if(!visible) return null
  const model=recordOverview(view,group)
  const subset=model.categories.find(([key])=>key===filter)?.[1]
  function choose(key:string){
    setFilter(key===filter?'':key)
    if(list.current){
      list.current.scrollTop=0
      if(window.innerWidth<=720) list.current.scrollIntoView({block:'start'})
    }
  }
  return <div className="workspace browsing records" inert={busy}>
    <section className="card list" ref={list}>
      <div className="listhead"><h2>{group.name}</h2><span>{(subset??model.items).length}</span></div>
      {subset ? <button className="clear-group" onClick={()=>choose('')} aria-label={'Clear filter '+filter}>
        {filter}<span aria-hidden="true">×</span></button> : <p className="note">{group.note}</p>}
      {!model.items.length && <p>No {group.name.toLowerCase()} in this snapshot.</p>}
      <RecordList items={subset??model.items} view={view} send={(_,id)=>{
        if(id && list.current) saved.current={id,top:list.current.scrollTop,y:window.scrollY}
        send('show',id)
      }}/>
    </section>
    <OverviewPanel model={model} filter={filter} choose={choose} group={group}/>
  </div>
}
