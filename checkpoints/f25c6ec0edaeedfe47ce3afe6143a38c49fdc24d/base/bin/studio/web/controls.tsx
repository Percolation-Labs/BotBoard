import { useState } from "react"
import { matches } from "../_build/default/core/browser/core/focus.js"
import type { Item } from '../schema.ts'
import "./reader.css"
import { commitInfo, section, type Screen } from './view.ts'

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
