import {Icon,NewCard,AssignmentState,BoardStatus} from "./cards.tsx"
import {useState, useEffect, useRef} from "react"
import type { CheckInfo, Item, Snapshot } from '../schema.ts'
import { workCards, standingCheck, cardInfo, splitDetail, isDraft, acceptance, related, selected, section, work, matching, caption, labels, activeCheck, type Screen } from './view.ts'

function timestamp(text:string){
  const pattern=/(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2}))/g
  return text.split(pattern).map((part,i)=>{
    if(i%2===0) return part
    const date=new Date(part)
    if(!Number.isFinite(date.valueOf())) return part
    const label=date.toLocaleString('en-GB',{day:'numeric',month:'short',year:'numeric',
      hour:'2-digit',minute:'2-digit',timeZoneName:'short'})
    return <time key={i} title={part} dateTime={part}>{label}</time>
  })
}

function AgentCard({item,view,send}:Screen & {item:Item}){
  const id=item.id.slice(6)
  const held=workCards(view).filter(i=>i.parent===item.id)
  const activity=splitDetail(item.detail,'Recent activity').lines[0]?.split(' · ')[0]
  const role=item.summary.split(' · ')[0]
  return <button className="choice agent-card" aria-haspopup="dialog" data-id={item.id} data-role={id}
    aria-pressed={view.selected===item.id} onClick={()=>send('show',item.id)}>
    <span className="agent-head">
      <span className="portrait"><Icon name="agent" size={23}/></span>
      <span className="identity"><strong>{item.name}</strong><small>{role}</small></span>
      <span className="held">{held.length} held</span>
    </span>
    <span className="tasks">
      {held.slice(0,3).map(card=><span key={card.id}>
        <AssignmentState card={card} view={view}/>{card.name}</span>)}
      {!held.length && 'No assigned cards'}
      {held.length>3 && <span>+{held.length-3} more</span>}
    </span>
    <span className="last-event"><Icon name="clock" size={14}/>
      {activity?<>Last recorded {timestamp(activity)}</>:'No recorded activity'}</span>
  </button>
}

export function Choices({items,view,send}:Screen & {items:Item[]}) {
  return <div className="choices">
    {items.map(item=><button key={item.id} data-id={item.id} className={"choice"+(!work(item)?" surface-link":"")} data-type={work(item)?.label}
      aria-pressed={item.id===view.selected} onClick={()=>send('show',item.id)}>
      {item.id.startsWith('commit/') && <Icon name="commit"/>}
      {!work(item) && <svg className="surface-symbol" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" aria-hidden="true"><path d={item.kind==='edge'?'M3 12h18m-6-6 6 6-6 6':'M4 4h16v16H4zM8 8h8M8 12h8M8 16h4'}/></svg>}
      {work(item)? <span className="record">
        <small>{work(item)?.label}</small>{item.name}<span>{timestamp(item.summary)}</span>
      </span>:<span className="surface-copy"><strong>{item.name}</strong><small>{item.kind} · {caption(item)}</small></span>}<span className="link-arrow" aria-hidden="true">→</span>
    </button>)}
    {!items.length && <p>No matches. Try another search.</p>}
  </div>
}

export function List(screen:Screen){
  const {view} = screen
  const group=section(view.query)
  const items=matching(view)
  const index=useRef<HTMLElement>(null)
  useEffect(()=>{
    const list=index.current
    if(!list) return
    const row=list.querySelector('button[aria-pressed="true"]')
    if(!row) {if(group?.query!=='@agents')list.scrollTop=0;return}
    const rect=row.getBoundingClientRect(), container=list.getBoundingClientRect()
    if(rect.top<container.top || rect.bottom>container.bottom)
      list.scrollTop+=rect.top-container.top-54
  },[view.selected, view.query])
  return <section ref={index} className="card list">
    <div className="listhead"><h2 className={group?"sr":undefined}>{group?.name ?? (view.query?'Results for “'+view.query+'”':'Project index')}</h2>
      <span>{items.length}</span></div>
    {group && <p className="note">{group.note}</p>}
    {group?.query==='@agents' && <BoardStatus {...screen}/>}
    {items.length===0 && group ? <p>No {group.name.toLowerCase()} in this snapshot.</p> :
      group?.query==='@agents' ? <div className="roster">
        {items.map(item=><AgentCard {...screen} item={item} key={item.id}/>)}
      </div> : <Choices {...screen} items={items}/>}
  </section>
}

export function CopySpec({text,label="Copy spec"}:{text:string;label?:string}){
  const [feedback,setFeedback]=useState('')
  async function copy(){
    try { await navigator.clipboard.writeText(text); setFeedback('Copied') }
    catch { setFeedback('Select the text and copy manually.') }
  }
  return <div className="copy"><button onClick={copy}>{label}</button>
    <small role="status">{feedback}</small></div>
}

function NodeLinks({item,view,send,children}:Screen & {item:Item,children:boolean}) {
  const files=item.files??[],interfaces=item.interfaces??[]
  return <>
    <dl className="surface-facts"><div><dt>Module</dt><dd>{item.module??item.id}</dd></div>
      <div><dt>Mapped files</dt><dd>{files.length}</dd></div>
      <div><dt>Interfaces</dt><dd>{interfaces.length}</dd></div></dl>
    <button className="destination-link" onClick={()=>send('context',item.id)}><span>Open schematic<small>{children?'Explore nested components':'View this surface'}</small></span><Icon name="forward"/></button>
    {files.length>0 && <><h3>Source at {view.commit.slice(0,8)}</h3><div className="changes source-links">{files.map(path=>
      <button key={path} title={path} disabled={path.startsWith('.')} onClick={()=>send('source',view.commit,path)}>
        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" aria-hidden="true"><path d="M5 3h10l4 4v14H5zM15 3v5h4M8 12h8M8 16h5"/></svg>
        <span>{path}</span><span className="link-arrow" aria-hidden="true">↗</span>
      </button>)}</div></>}
    {interfaces.length>0 && <><h3>Public interfaces</h3><ul className="interface-list">{interfaces.map(name=><li key={name}><code>{name}</code></li>)}</ul></>}
  </>
}

function lookupCheck(view:Snapshot, name:string): CheckInfo {
  const hit=(view.checks??[]).find(c=>c.name===name)
  return hit ?? {name, clock:'push', auto:true, kind:'', summary:'', status:'unknown', detail:''}
}

function boundaryCheckNames(view:Snapshot, item:Item): string[] {
  if (item.kind!=='node') return []
  const nodes=new Set<string>()
  const walk=(id:string)=>{
    if (nodes.has(id)) return
    nodes.add(id)
    for (const row of view.items)
      if (row.kind==='node' && row.parent===id) walk(row.id)
  }
  walk(item.id)
  const seen=new Set<string>()
  const names:string[]=[]
  const add=(n:string)=>{ if (!seen.has(n)) { seen.add(n); names.push(n) } }
  for (const row of view.items) {
    if (row.kind==='node' && nodes.has(row.id)) row.checks.forEach(add)
    else if (row.kind==='edge' && (nodes.has(row.from) || nodes.has(row.to))) row.checks.forEach(add)
  }
  return names
}

function BoundaryRisks({item}:{item:Item}) {
  const risks=item.risks??[]
  if (!risks.length) return null
  const unguarded=item.checks.length===0
  return <section className={'risk-box'+(unguarded?' is-unguarded':'')} aria-label="Perceived boundary risks">
    <div className="risk-head">
      <strong>Perceived boundary risks</strong>
      {unguarded && <span className="tag layer-manual">Unguarded</span>}
    </div>
    <ul>{risks.map((risk,i)=><li key={i}>⚠ {risk}</li>)}</ul>
    {unguarded && <p className="risk-hint">No boundary check guards this surface yet. Declare a check in .botboard/studio.json.</p>}
  </section>
}

function formatDuration(ms?:number) {
  if (ms===undefined) return ''
  return ms<1000 ? `${ms}ms` : `${(ms/1000).toFixed(1)}s`
}

function CheckRow({c,itemId,controls,busy,send,showSummary}:{
  c:CheckInfo; itemId:string; controls:boolean; busy:boolean; send:Screen['send']; showSummary?:boolean
}) {
  const live=useRef<HTMLPreElement>(null)
  useEffect(()=>{
    if (live.current) live.current.scrollTop=live.current.scrollHeight
  },[c.detail])
  return <li data-state={c.status} title={c.status!=='running' && c.detail ? c.detail : undefined}>
    <div className="check-row">
      <span className="check-name"><Icon name={c.status} size={15}/><strong>{c.name}</strong></span>
      <span className="check-tags">
        <span className={'tag clock-'+c.clock}>{c.clock}</span>
        <span className={'tag '+(c.auto?'layer-auto':'layer-manual')}>{c.auto?'auto':'manual'}</span>
        {c.kind && <span className="tag">{c.kind}</span>}
        <span className="check-state">{labels[c.status]}</span>
        {c.durationMs!==undefined && <span className="check-duration">{formatDuration(c.durationMs)}</span>}
      </span>
      {controls && <button className="check-run" disabled={busy}
        onClick={()=>send('run_here',itemId,c.name)}>Run</button>}
    </div>
    {showSummary && c.summary && <p className="check-summary">{c.summary}</p>}
    {c.status==='running' && c.detail && <pre ref={live} className="check-live" aria-live="polite">{c.detail}</pre>}
  </li>
}

function CheckLayers({item,view,send,controls}:Screen & {item:Item;controls:boolean}) {
  const busy=Boolean(activeCheck(view))
  const recordingEnabled=view.items.some(standingCheck)
  const own=item.checks.map(name=>lookupCheck(view, name))
  const ownAuto=own.filter(c=>c.auto)
  const ownManual=own.filter(c=>!c.auto)
  const boundaries=boundaryCheckNames(view, item).map(name=>lookupCheck(view, name))
  const extraBoundaries=boundaries.filter(c=>!item.checks.includes(c.name))
  const boundaryAuto=boundaries.filter(c=>c.auto)
  const boundaryManual=boundaries.filter(c=>!c.auto)
  if (!own.length && !extraBoundaries.length) return null
  return <section className="check-layers" aria-label="Surface checks">
    {own.length>0 && <>
      <p className="scope">Boundary checks on {view.commit.slice(0,8)}{!controls?' · Enable Controls to run':''}</p>
      <ul className="check-list">{own.map(c=>
        <CheckRow key={c.name} c={c} itemId={item.id} controls={controls} busy={busy} send={send} showSummary/>)}</ul>
      {controls && <div className="pair check-actions">
        {ownAuto.length>0 && ownManual.length>0 ? <>
          <button className="primary" disabled={busy}
            onClick={()=>send('run_here',item.id,'auto')}>Run auto ({ownAuto.length})</button>
          <button disabled={busy}
            onClick={()=>send('run_here',item.id,'all')}>Run all layers ({own.length})</button>
        </> : <button className="primary" disabled={busy}
          onClick={()=>send('run_here',item.id)}>Run here</button>}
      </div>}
    </>}
    {extraBoundaries.length>0 && <div className="boundary-exercise">
      <p className="scope">Incident boundary checks · {boundaryAuto.length} auto{boundaryManual.length>0?` · ${boundaryManual.length} manual`:''}</p>
      <ul className="check-list">{extraBoundaries.map(c=>
        <CheckRow key={c.name} c={c} itemId={item.id} controls={controls} busy={busy} send={send}/>)}</ul>
      {controls && <div className="pair check-actions">
        {boundaryAuto.length>0 && <button className="primary" disabled={busy}
          onClick={()=>send('run_here',item.id,'boundaries')}>Exercise boundaries ({boundaryAuto.length})</button>}
        {boundaryManual.length>0 && <button disabled={busy}
          onClick={()=>send('run_here',item.id,'boundaries:all')}>All layers ({boundaries.length})</button>}
      </div>}
    </div>}
    {controls && !recordingEnabled && <div className="enable-recording">
      <button disabled={busy} onClick={()=>send('enable_recording')}>Enable board recording</button>
      <p>Registers studio agent &amp; claims exercise card so checks record durably on the board.</p>
    </div>}
  </section>
}

function ItemDetail({item,view,send,controls}:Screen & {item:Item;controls:boolean}) {
  const agent=item.id.startsWith('agent/')
  const children=item.kind==='node' && view.items.some(row=>row.kind==='node' && row.parent===item.id)
  return <>
    {item.id.startsWith('card/') ? <div className="card-status">
      <AssignmentState card={item} view={view}/><code>{item.id.slice(5)}</code>
    </div> : item.kind==='edge' ? <div className="edge-meta">
      <small>Selected edge</small>
      {item.edgeKind && <span className={`edge-kind-pill kind-${item.edgeKind}`}>{item.edgeKind}</span>}
      {item.from && item.to && <code className="edge-route">{cleanDraftId(item.from)} → {cleanDraftId(item.to)}</code>}
    </div> : <small>Selected {work(item)?.label.toLowerCase() ?? item.kind}</small>}
    <h2>{agent && <Icon name="agent"/>} {item.name}</h2>
    {item.id.startsWith('card/') ? <CardFacts item={item}/> : <p>{agent?item.summary.split(' · ')[0]:timestamp(item.summary)}</p>}
    {item.id.startsWith('agent/') && <Assignments item={item} view={view} send={send}/>}
    {item.kind==='node' && <NodeLinks item={item} view={view} send={send} children={children}/> }
    {controls && item.kind==='node' && <DraftEdge key={"edge-"+view.revision} item={item} view={view} send={send}/>}
    {isDraft(item) ? <DraftDetail key={"detail-"+view.revision} item={item} view={view} send={send} controls={controls}/> : <>
    {!agent && !item.id.startsWith('card/') && <div className={'badge '+item.status}>{item.id.startsWith('review/') ?
      (item.status==='running'?'Pending':item.status==='passed'?'Ready':item.status==='failed'?'Failed':'Unknown') : caption(item)}</div>}
    <Provenance view={view} send={send} item={item}/>
    {controls && item.id.startsWith('spec/') && item.detail && <CopySpec text={item.detail}/>}
    <BoundaryRisks item={item}/>
    <CheckLayers item={item} view={view} send={send} controls={controls}/>
    {controls && <>
    <div className="pair">
      <button onClick={()=>send('expand',item.id)}>Expand</button>
      <button onClick={()=>send('explain',item.id)}>Explain</button>
    </div>
    <button className="ask" disabled={Boolean(view.pending)}
      onClick={()=>send('suggestions',item.id,'Which view best explains this selection?')}>
      {view.pending?'Awaiting an agent reply…':'Ask for a view suggestion'}
    </button></>}</>}
  </>
}

export function Inspector(screen:Screen & {controls:boolean}) {
  const {view}=screen
  const group = section(view.query)
  const focus = selected(view)
  const item = group && !focus?.id.startsWith(group.prefix) ? undefined : focus
  const relations = item ? related(view.items,item) : group ? [] : view.items.filter(i=>i.kind==='node' && i.parent===view.scope)
  return <aside key={view.selected} className="card inspector" aria-label="Selection inspector">
    {screen.controls && !group && <DraftNode key={view.revision} {...screen}/>}
    {item ? <ItemDetail {...screen} item={item}/> :
      group ? <><small>Shared view</small><h2>Choose a {group.label.toLowerCase()}</h2>
        <p>Select a record to read its source and follow its links.</p></> :
      <><small>Shared view</small><h2>Choose a surface</h2>
        <p>Select a module, crossing or claim to inspect its checks. Open History for committed files and diffs.</p></>}
    {view.pending && <p className="evidence">{view.pending}</p>}
    {relations.length>0 && !item?.id.startsWith('agent/') && <>
      <h3>{work(item)?'Linked work':item?'Related surfaces':'Modules'}</h3>
      <Choices {...screen} items={relations}/>
    </>}
  </aside>
}

export function Detail(screen:Screen) {
  const item=selected(screen.view)
  if(!item) return <List {...screen}/>
  return <section className="card">
    <div className="edge-meta">
      <small>Detail · {item.kind}</small>
      {item.kind==='edge' && item.edgeKind && <span className={`edge-kind-pill kind-${item.edgeKind}`}>{item.edgeKind}</span>}
    </div>
    <h2>{item.name}</h2>
    <p>{screen.view.mode==="explain" ? screen.view.message : item.summary}</p>
    {screen.view.mode === "expand" && <>
      <h3>Connected items</h3>
      <Choices {...screen} items={related(screen.view.items,item)}/>
    </>}
    <h3>{work(item)?"Source detail":"Evidence"}</h3><p className="evidence">{item.detail || 'No result recorded for this selection.'}</p>
    <h3>Current revision</h3><code>{screen.view.commit}</code>
  </section>
}

const edgeKinds = ['sync', 'async', 'ui', 'aspect', 'data'] as const

function DraftNode({send}:Screen) {
  const [open,setOpen]=useState(false)
  return <div className="node-create">
    <button aria-label="Draft node" aria-expanded={open} onClick={()=>setOpen(!open)}>Draft node</button>
    {open && <form className="draft" onSubmit={e=>{
      e.preventDefault()
      const data = new FormData(e.currentTarget)
      send('draft_node',String(data.get('slug')).trim(),String(data.get('responsibility')).trim())
    }}>
      <label>Module ID<input name="slug" required maxLength={64}
        placeholder="slug or parent/child (e.g. payments/reconciler)"
        pattern="[a-z][a-z0-9-]{0,31}(/[a-z][a-z0-9-]{0,31})*"/></label>
      <p className="draft-hint">Supports top-level slugs (<code>event-log</code>) or nested <code>parent/child</code> paths (<code>payments/reconciler</code>).</p>
      <label>Responsibility<textarea name="responsibility" required maxLength={1024}
        placeholder="What will this module own?"/></label>
      <button className="primary">Add node</button>
      <p>Shared draft · Clears on restart or revision change.</p>
    </form>}
  </div>
}

function DraftEdge({view,send,item}:Screen & {item:Item}) {
  return <form className="draft link" onSubmit={e=>{
    e.preventDefault()
    const data = new FormData(e.currentTarget)
    const dest = String(data.get("destination"))
    const kind = String(data.get("kind") ?? "")
    const query = kind ? `${dest}::${kind}` : dest
    send("draft_edge",item.id,query)
  }}>
    <label>Destination<select required name="destination" defaultValue="">
      <option value="" disabled>Choose module</option>
      {view.items.filter(i=>i.kind==="node" && i.id!==item.id)
        .map(i=><option key={i.id} value={i.id}>{i.name}</option>)}
    </select></label>
    <div className="draft-link-row">
      <label>Crossing kind<select name="kind" defaultValue="">
        <option value="">kind (optional)</option>
        {edgeKinds.map(k=><option key={k} value={k}>{k}</option>)}
      </select></label>
      <button>Add edge</button>
    </div>
  </form>
}

function cleanDraftId(id:string) {
  return id.replace(/^draft\//,'')
}

function edgeSlug(id:string) {
  return cleanDraftId(id).replaceAll(':','-to-').replaceAll('/','-').replace(/[^a-z0-9-_]/g,'-').slice(0,64)
}

function draftStudioSnippet(view:Snapshot) {
  const drafts=view.items.filter(isDraft)
  const checks:Record<string,{argv:string[];clock:string;kind:string;summary:string}>={}
  const nodes=drafts.filter(d=>d.kind==='node').map(d=>{
    const id=cleanDraftId(d.id)
    const parent=d.parent ? cleanDraftId(d.parent) : ''
    const mod=parent ? (d.module ? cleanDraftId(d.module) : parent.split('/')[0]) : ''
    const risks=d.risks??[]
    const acc=acceptance(d.detail).trim()
    for(const checkName of d.checks) {
      if(!checks[checkName]) {
        checks[checkName]={
          argv:['./test/run',checkName],
          clock:'push',
          kind:'contract',
          summary:acc || risks[0] || `Verify ${d.name}`,
        }
      }
    }
    return {
      id,
      ...(parent ? {parent, module:mod} : {}),
      name:d.name,
      summary:d.summary,
      ...(d.checks.length ? {checks:d.checks} : {}),
      ...(risks.length ? {risks} : {}),
    }
  })
  const edges=drafts.filter(d=>d.kind==='edge').map(d=>{
    const id=edgeSlug(d.id)
    const risks=d.risks??[]
    const acc=acceptance(d.detail).trim()
    const edgeChecks=d.checks.length ? d.checks : (risks.length || acc) ? [`${id}-contract`] : []
    for(const checkName of edgeChecks) {
      if(!checks[checkName]) {
        checks[checkName]={
          argv:['./test/run',d.checks.length ? checkName : id],
          clock:'push',
          kind:'contract',
          summary:acc || risks[0] || `Verify ${d.name} boundary`,
        }
      }
    }
    return {
      id,
      from:cleanDraftId(d.from),
      to:cleanDraftId(d.to),
      name:d.name,
      summary:d.summary,
      ...(d.edgeKind ? {kind:d.edgeKind} : {}),
      ...(edgeChecks.length ? {checks:edgeChecks} : {}),
      ...(risks.length ? {risks} : {}),
    }
  })
  const snippet:Record<string,unknown>={format:1}
  if(Object.keys(checks).length) snippet.checks=checks
  if(nodes.length) snippet.nodes=nodes
  if(edges.length) snippet.edges=edges
  return JSON.stringify(snippet,null,2)
}

function DraftDetail({item,view,send,controls}:Screen & {item:Item;controls:boolean}) {
  const snippet=draftStudioSnippet(view)
  return <>
    {controls && <NewCard item={item}/>}
    <p className="draft-marker">Draft · Shared until restart or source change</p>
    <BoundaryRisks item={item}/>

    {item.checks.length>0 && <section className="planned-checks" aria-label="Planned checks">
      <strong>Planned checks</strong>
      <div className="planned-check-list">
        {item.checks.map(name=><span key={name} className="tag layer-auto">{name}</span>)}
      </div>
    </section>}

    {controls && <form className="draft draft-check-form" onSubmit={e=>{
      e.preventDefault()
      const form=e.currentTarget
      const slug=String(new FormData(form).get("check")).trim()
      if(slug) { send("draft_check",item.id,slug); form.reset() }
    }}>
      <label>Add planned check<input name="check" maxLength={64} required
        pattern="[a-z][a-z0-9_-]{0,63}"
        placeholder="e.g. outbox-contract"/></label>
      <button>Add check</button>
    </form>}

    {controls && <form className="draft" onSubmit={e=>{
      e.preventDefault()
      const form=e.currentTarget
      const risk=String(new FormData(form).get("risk")).trim()
      if(risk) { send("draft_risk",item.id,risk); form.reset() }
    }}>
      <label>Add boundary risk<input name="risk" maxLength={256} required
        placeholder="e.g. Timeout after remote capture leaves state Pending"/></label>
      <button>Record risk</button>
    </form>}

    {controls && <form className="draft" onSubmit={e=>{
      e.preventDefault()
      send("draft_note",item.id,String(new FormData(e.currentTarget).get("criterion")))
    }}>
      <label>Acceptance<textarea name="criterion" maxLength={1024} required
        defaultValue={acceptance(item.detail)} placeholder="What observable result will verify this?"/></label>
      <button className="primary">Save acceptance</button>
    </form>}
    <details className="raw-card">
      <summary>Promote to .botboard/studio.json</summary>
      <p className="evidence">{snippet}</p>
      {controls && <CopySpec text={snippet} label="Copy studio.json snippet"/>}
    </details>
    <div className="briefs">
      <h3>Handoff briefs</h3>
      <p className="evidence">{item.detail}</p>
      {controls && <CopySpec text={item.detail} label="Copy briefs"/>}
    </div>
    {controls && <button className="discard" onClick={()=>send('discard_draft',item.id)}>Discard draft</button>}
  </>
}

function Provenance({view,send,item}:Screen & {item:Item}){
  const commit=item.id.startsWith('commit/')
  const sha=/^(commit|decision|spec)\//.test(item.id) ? item.id.split('/')[1] : view.commit
  const {text,lines}=splitDetail(item.detail,commit?'Changed files':'Recent activity')
  return <>
    {!view.reader && <div className="inspect-tools" aria-label="Source navigation">
      <button onClick={()=>send('files',sha)}>Files</button>
      <button onClick={()=>send('diff',sha)}>Diff</button>
      <button onClick={()=>send('historical',sha)}>Historical map</button>
    </div>}
    {item.id.startsWith('card/') ? <details className="raw-card">
      <summary>Board record and checks</summary><p className="evidence">{text}</p>
    </details> : !item.id.startsWith('agent/') && text && <details className="raw-card" open={item.status==='failed' || item.status==='unrecorded'}><summary>Provenance and evidence</summary><p className="evidence">{text}</p></details>}
    {lines.length>0 && <>
      <h3>{commit?'Changed files':'Recent activity'}</h3>
      {commit ? <div className="changes">{lines.map(path=>
        <button key={path} onClick={()=>send('diff',sha,path)}>{path}</button>)}</div> :
        <ol className="activity">{lines.map((line,i)=><li key={i}><Icon name="activity" size={15}/>{timestamp(line)}</li>)}</ol>}
    </>}
  </>
}


function Assignments({item,view,send}:Screen & {item:Item}){
  const cards=workCards(view).filter(i=>i.parent===item.id)
  const checks=view.items.find(i=>standingCheck(i) && i.parent===item.id)
  if (!cards.length && !checks) return null
  return <>
    {checks && <button className="choice held-task" data-id={checks.id}
      onClick={()=>send('show',checks.id)}>
      <Icon name="unknown"/>View verification record<Icon name="forward" size={16}/>
    </button>}
    {cards.length>0 && <h3>Held cards</h3>}
    {cards.map(card=><button key={card.id} className="choice held-task" data-id={card.id}
      onClick={()=>send('show',card.id)}>
      <AssignmentState card={card} view={view}/><strong>{card.name}</strong>
      <Icon name="forward" size={16}/>
    </button>)}
  </>
}

function CardFacts({item}:{item:Item}){
  const info=cardInfo(item)
  return <div className="card-facts">
    <div className="ticket-foot">
      {info.modules.map(m=><span key={m} className={'tag '+m}>{m}</span>)}
      <span className="owner">{info.owner || (info.state==='done'?'': 'Unassigned')}</span>
    </div>
    {info.reason && <p className="wait-reason">{info.reason}</p>}
    <h3>Acceptance</h3><p>{info.acceptance}</p>
  </div>
}
