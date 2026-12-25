import {useEffect, useState, type FormEvent} from 'react'
import {z} from 'zod'
import {ObservatoryPanels, observatoryFields} from './experiment_observatory'
import './experiment.css'

const event=z.object({kind:z.string(),count:z.int().nonnegative()})
const auditSchema=z.object({board:z.string(),project:z.string(),events:z.array(event),
  unavailable:z.array(z.string()),derived:z.array(z.string()),records_scanned:z.int(),truncated:z.boolean(),
  ci_breaks:z.array(event),
  agent_models:z.object({declared:z.int(),undeclared:z.int(),agents:z.array(z.object({agent:z.string(),model:z.string()}))})})
const recall=z.object({predicted:z.int().nonnegative(),hits:z.int().nonnegative(),of:z.int().nonnegative(),fraction:z.number(),precision:z.number()})
const touch=z.object({commits:z.int().nonnegative(),of:z.int().nonnegative(),fraction:z.number()})
const localityWindow=z.object({commits:z.int().nonnegative(),local:z.int().nonnegative(),cross_boundary:z.int().nonnegative(),unmapped:z.int().nonnegative(),local_fraction:z.number(),classified:z.int().nonnegative()})
const boardSchema=z.object({branch:z.string(),project:z.string(),records_scanned:z.int(),truncated:z.boolean(),
  events:z.array(event),ci_breaks:z.array(event).optional(),
  agents_declared:z.int().optional(),agents_undeclared:z.int().optional(),
  agent_models:z.object({declared:z.int(),undeclared:z.int()}).optional()})
const hotspot=z.object({left:z.string(),right:z.string(),cochanges:z.int().positive(),boundary:z.enum(['within','crosses','unmapped'])})
const reportSchema=z.object({repository:z.string(),head:z.string(),commits:z.int(),commits_used:z.int(),
  excluded_commits:z.int(),excluded_by_rule:z.object({no_source_files:z.int(),more_than_40_source_paths:z.int(),noise_subject:z.int()}),
  source_files:z.int(),boundary_groups:z.int(),strong_pairs:z.int(),
  cross_directory_pairs:z.int(),classified_boundary_pairs:z.int().optional(),unmapped_boundary_pairs:z.int().optional(),boundary_gap:z.number(),boundary_basis:z.string(),dependency_basis:z.string(),
  cochange_hotspots:z.array(hotspot).optional(),future_pair_count:z.int(),
  prediction:z.object({cochange_map:recall,busy_files:recall,cargo_dependencies:recall}),
  fix_proxy:z.object({candidate_fix_or_revert_commits:z.int(),touching_cross_boundary_linked_files:touch,touching_busy_files:touch}),
  change_locality:z.object({basis:z.string(),training:localityWindow,holdout:localityWindow}).optional(),
  ...observatoryFields,
  board_observability:z.array(boardSchema),
  noise_rules:z.array(z.string()),sample_window:z.string(),packages:z.array(z.string())})
type Audit=z.infer<typeof auditSchema>
type Report=z.infer<typeof reportSchema>
const savedSchema=z.object({url:z.string(),analyzedAt:z.string(),report:reportSchema})
type Saved=z.infer<typeof savedSchema>

async function getAudit():Promise<Audit>{
  const response=await fetch('/v1/experiment/self',{cache:'no-store'})
  if(!response.ok) throw new Error('Could not read the BotBoard event history.')
  return auditSchema.parse(await response.json())
}
async function analyzeLocal():Promise<Report>{
  const response=await fetch('/v1/experiment/local',{cache:'no-store',signal:AbortSignal.timeout(240000)})
  const body:unknown=await response.json()
  if(!response.ok){
    if(typeof body==='object'&&body&&'error'in body&&typeof body.error==='string') throw new Error(body.error)
    throw new Error('Could not analyze the local repository.')
  }
  return reportSchema.parse(body)
}
async function clone(url:string,refresh=false):Promise<Report>{
  const response=await fetch('/v1/experiment/clone',{method:'POST',headers:{'X-Studio':'1','Content-Type':'application/json'},
    body:JSON.stringify({url,refresh}),signal:AbortSignal.timeout(240000)})
  const body:unknown=await response.json()
  if(!response.ok){
    if(typeof body==='object'&&body&&'error'in body&&typeof body.error==='string') throw new Error(body.error)
    throw new Error('Could not analyze this repository.')
  }
  return reportSchema.parse(body)
}
function Rate({label,value}:{label:string,value:z.infer<typeof recall>}){
  const percent=Math.round(value.fraction*100)
  return <div className="experiment-rate"><strong>{label}</strong><span>{percent}%</span>
    <small>Recall · {value.hits} of {value.of} future pairs</small>
    <small>Precision · {Math.round(value.precision*100)}% of {value.predicted.toLocaleString()} candidates</small></div>
}
function profile(data:Report){
  const coupling=data.classified_boundary_pairs===undefined?'Refresh needed':data.classified_boundary_pairs===0?'Unrated':data.boundary_gap>=.4?'High':data.boundary_gap>=.15?'Moderate':'Low'
  const map=data.prediction.cochange_map, busy=data.prediction.busy_files
  const recallAhead=map.fraction>busy.fraction, precisionAhead=map.precision>busy.precision
  const signal=recallAhead&&precisionAhead?'Ahead of busy-file baseline':!recallAhead&&!precisionAhead?'Behind busy-file baseline':'Mixed against busy-file baseline'
  const support=data.future_pair_count>=1000&&data.commits_used>=100?'Broad':data.future_pair_count>=100&&data.commits_used>=30?'Usable':'Limited'
  return {coupling,signal,support}
}
function Profile({data}:{data:Report}){
  const rating=profile(data)
  return <div className="rating-grid" aria-label={`Metric profile for ${data.repository}`}>
    <div><small>Boundary coupling</small><b>{rating.coupling}</b><span>{Math.round(data.boundary_gap*100)}% of mapped strong pairs cross the declared boundary</span></div>
    <div><small>Co-change signal</small><b>{rating.signal}</b><span>Recall {Math.round(data.prediction.cochange_map.fraction*100)}% vs {Math.round(data.prediction.busy_files.fraction*100)}%; precision {Math.round(data.prediction.cochange_map.precision*100)}% vs {Math.round(data.prediction.busy_files.precision*100)}%</span></div>
    <div><small>Sample support</small><b>{rating.support}</b><span>{data.commits_used.toLocaleString()} usable commits · {data.future_pair_count.toLocaleString()} holdout pairs</span></div>
  </div>
}
function SurfaceCoverage({data}:{data:Report}){
  const cargo=data.boundary_basis.includes('Cargo')
  const board=data.board_observability.length>0
  const mapped=data.classified_boundary_pairs??0
  const topology=mapped===0?'Limited':data.boundary_basis.includes('top-level directories')?'Inferred':'Observed'
  const rows=[
    ['Culture',board?'Partial':'Unmeasured',board?'Board events show accepted workflow activity; Git cannot establish whether project conventions are followed.':'Git history cannot establish whether project conventions are followed.'],
    ['Topology',topology,`${data.boundary_basis}; repeated file pairs show where changes span the selected groups.`],
    ['Shared things','Proxy','File pairs are visible, but named shared types, refs, settings and commands are not identified.'],
    ['Typed flows',cargo?'Partial':'Unmeasured',cargo?'Cargo dependency edges are visible; the values and contracts carried across them are not.':'Dependency and value flow need a declared project map or language-aware analysis.'],
    ['Aspects','Unmeasured','Cross-cutting concerns such as auth, logging and retries are not inferred from file paths.'],
  ] as const
  return <section className="experiment-section surface-coverage"><p className="eyebrow">SURFACE ENGINEERING LENSES</p><h3>What this project snapshot can tell us</h3>
    <p className="experiment-intro">Coverage is not a grade. It shows which parts of the project’s change surface have evidence, and where a human map or richer instrumentation is needed.</p>
    <div className="surface-coverage-grid">{rows.map(([name,state,note])=><div key={name}><strong>{name}</strong><span>{state}</span><p>{note}</p></div>)}</div>
  </section>
}
function Audit({data}:{data:Audit}){
  const seen=data.events.filter(row=>row.count>0).length
  return <section className="experiment-section">
    <div className="experiment-heading"><div><p className="eyebrow">BOTBOARD · OBSERVED EVENTS</p><h2>What the board can measure</h2></div>
      <code>{data.board.slice(0,12)}</code></div>
    <p className="experiment-intro">Counts are read from {data.records_scanned.toLocaleString()} board records on this project. Older records are classified from their stored request.{data.truncated?' The scan reached its 10,000-record limit.':''}</p>
    <div className="instrumentation"><b>{seen} of {data.events.length} event kinds occurred in this history</b><span>Zero means no matching event was observed; it does not mean the protocol cannot record that event.</span></div>
    <div className="event-grid">{data.events.map(row=><div key={row.kind}><code>{row.kind}</code><b>{row.count}</b></div>)}</div>
    <div className="recorded-breaks"><b>Recorded CI breaks</b>{data.ci_breaks.length===0?<span>None recorded.</span>:data.ci_breaks.map(item=><span key={item.kind}>{item.kind} · {item.count}</span>)}</div>
    <p className="experiment-intro">Break reports are explicit `bb ci break` messages. A recorded report does not mean Studio observed or captured the original refusal.</p>
    <div className="experiment-columns"><div><h3>Model declarations</h3><p>{data.agent_models.declared} declared · {data.agent_models.undeclared} undeclared. Labels are self-reported and do not authenticate the runtime.</p></div>
      <div><h3>Can derive from Git</h3><ul>{data.derived.map(x=><li key={x}>{x}</li>)}</ul></div>
      <div><h3>Not recorded by the protocol</h3><ul>{data.unavailable.map(x=><li key={x}>{x}</li>)}</ul></div></div>
  </section>
}
function Analysis({data}:{data:Report}){
  const mapped=data.classified_boundary_pairs
  const boundaryPercent=mapped===undefined||mapped===0?'—':`${Math.round(data.boundary_gap*100)}%`
  return <section className="experiment-section">
    <div className="experiment-heading"><div><p className="eyebrow">FULL HISTORY · FIRST-PARENT TIMELINE</p><h2>{data.repository}</h2></div><code>{data.head.slice(0,12)}</code></div>
    <p className="experiment-intro">{data.sample_window}. Commits label coordination demand here; they do not establish defects or conflicts.</p>
    <div className="experiment-stats"><div><b>{data.commits.toLocaleString()}</b><span>commits read</span></div>
      <div><b>{data.source_files.toLocaleString()}</b><span>source files</span></div>
      <div><b>{data.strong_pairs.toLocaleString()}</b><span>strong file pairs</span></div>
      <div><b>{boundaryPercent}</b><span>mapped strong pairs across declared boundaries</span></div></div>
    <h3>Metric profile</h3><Profile data={data}/>
    <p className="experiment-intro">Boundary basis: {data.boundary_basis}. {mapped===undefined?'This saved report predates boundary coverage accounting; fetch the latest snapshot for a corrected rating.':`${mapped.toLocaleString()} of ${data.strong_pairs.toLocaleString()} strong pairs fit that map; ${(data.unmapped_boundary_pairs??0).toLocaleString()} could not be assigned and are left out of the boundary rate.`} {mapped===0?'There is not enough mapped repeated-pair evidence to rate this boundary. ':''}Declared-group baseline: {data.dependency_basis}. Prediction candidate counts differ, so these coverage rates screen hypotheses; they do not rank a winning model.</p>
    <h3>Repeatedly coupled file pairs</h3>
    <p className="experiment-intro">These file pairs changed together at least three times in the training history. A cross-boundary pair is a place to inspect a shared contract or a deliberate coordination seam; it is not a defect by itself.</p>
    {!data.cochange_hotspots?<p className="experiment-intro">This saved report predates file-pair detail; fetch the latest snapshot to inspect the seams.</p>:data.cochange_hotspots.length===0?<p className="experiment-intro">No file pair met the repeat threshold in the training sample.</p>:<div className="hotspot-list">{data.cochange_hotspots.map(pair=><div key={pair.left+'|'+pair.right}>
      <div><code>{pair.left}</code><span aria-hidden="true">↔</span><code>{pair.right}</code></div>
      <b>{pair.cochanges}×</b><small>{pair.boundary==='crosses'?'Crosses the selected boundary':pair.boundary==='within'?'Within one selected group':'Boundary not assigned'}</small>
    </div>)}</div>}
    <h3>Out-of-time coordination signal · H4 context</h3>
    <p className="experiment-intro">Share of future co-changing file pairs seen in each earlier signal. Cargo dependencies form the declared package graph for this sample. Future co-change is a coordination proxy, not an observed defect.</p>
    <div className="experiment-rates"><Rate label="Co-change map" value={data.prediction.cochange_map}/>
      <Rate label="Busy files" value={data.prediction.busy_files}/><Rate label="Declared groups" value={data.prediction.cargo_dependencies}/></div>
    <h3>Change locality · H3 proxy</h3>
    {!data.change_locality?<p className="experiment-intro">This saved report predates the H3 measure. Refresh the snapshot to calculate it.</p>:<><p className="experiment-intro">Source commits are used as a proxy for finished cards. A commit is local when every selected source file maps to one declared group; commits with unmapped files are excluded from the fraction.</p>
    <div className="experiment-columns">{([['Training',data.change_locality.training],['Six-month holdout',data.change_locality.holdout]] as const).map(([label,value])=><div key={label}><h3>{label}</h3><p>{value.classified===0?'No classified source commits':`${Math.round(value.local_fraction*100)}% local · ${value.local} of ${value.classified} classified commits`}</p><p>{value.cross_boundary} crossed groups · {value.unmapped} had unmapped files · {value.commits} total commits.</p></div>)}</div></>}
    <ObservatoryPanels data={data}/>
    <SurfaceCoverage data={data}/>
    <div className="experiment-columns"><div><h3>Sample</h3><p>{data.commits_used.toLocaleString()} commits kept · {data.excluded_commits.toLocaleString()} excluded · {data.boundary_groups} declared boundary groups.</p>
      <p>{data.excluded_by_rule.no_source_files.toLocaleString()} had no selected source paths · {data.excluded_by_rule.more_than_40_source_paths.toLocaleString()} were large changes · {data.excluded_by_rule.noise_subject.toLocaleString()} matched noise labels.</p></div>
      <div><h3>Noise rules</h3><ul>{data.noise_rules.map(x=><li key={x}>{x}</li>)}</ul></div></div>
    <div className="experiment-columns"><div><h3>Repair labels · H6 proxy</h3><p>{data.fix_proxy.candidate_fix_or_revert_commits.toLocaleString()} holdout commits have a fix or revert subject. This message heuristic is not verified defect or rework data.</p></div>
      <div><h3>Files touched by candidate repairs</h3><p>{Math.round(data.fix_proxy.touching_cross_boundary_linked_files.fraction*100)}% touched historically linked cross-boundary files · {Math.round(data.fix_proxy.touching_busy_files.fraction*100)}% touched busy files.</p></div></div>
    <h3>BotBoard protocol observability</h3>
    {data.board_observability.length===0?<p className="experiment-intro">No matching BotBoard board ref was found in the clone. Protocol event metrics are unavailable for this repository snapshot.</p>:<div className="board-stream-grid">{data.board_observability.map((board,idx)=>{
      const declared=board.agents_declared ?? board.agent_models?.declared ?? 0
      const undeclared=board.agents_undeclared ?? board.agent_models?.undeclared ?? 0
      return <div key={board.branch+'@'+board.project+'#'+idx}>
      <div className="experiment-heading"><b>{board.project}</b><code>{board.branch}</code></div>
      <p>{board.records_scanned.toLocaleString()} board records scanned{board.truncated?' · scan reached 10,000 records':''} · {declared} model declarations · {undeclared} undeclared agents</p>
      <div className="recorded-breaks"><b>Recorded CI breaks</b>{!board.ci_breaks?<span>Refresh snapshot for this metric.</span>:board.ci_breaks.length===0?<span>None recorded.</span>:board.ci_breaks.map(item=><span key={item.kind}>{item.kind} · {item.count}</span>)}</div>
      <p className="experiment-intro">These are explicit `bb ci break` reports. Rejected guards and pushes are not captured automatically.</p>
      <div className="event-grid">{board.events.map(row=><div key={row.kind}><code>{row.kind}</code><b>{row.count}</b></div>)}</div>
    </div>})}</div>}
    <details><summary>Declared groups in sample</summary><p>{data.packages.join(' · ')||'No declared groups found.'}</p></details>
  </section>
}
function Comparison({saved,active,onOpen,onRemove}:{saved:Saved[],active:string,onOpen:(key:string)=>void,onRemove:(key:string)=>void}){
  if(saved.length===0)return null
  return <section className="experiment-section">
    <div className="experiment-heading"><div><p className="eyebrow">LOCAL PROJECT LIBRARY</p><h2>Compare opened repositories</h2></div><span className="experiment-count">{saved.length} saved</span></div>
    <p className="experiment-intro">Reports are stored in this browser. Each row keeps its inspected Git head so comparisons remain tied to a specific snapshot.</p>
    <div className="comparison-scroll"><table className="comparison-table"><thead><tr><th>Repository</th><th>Boundary coupling</th><th>Co-change signal</th><th>Sample support</th><th>BotBoard event log</th><th/></tr></thead>
      <tbody>{saved.map(item=>{const key=item.report.repository+'@'+item.report.head;const rate=profile(item.report);const boards=item.report.board_observability;return <tr key={key} className={key===active?'is-active':''}>
        <th><button className="project-open" onClick={()=>onOpen(key)}>{item.report.repository}</button><small>{item.report.head.slice(0,12)}</small></th>
        <td>{rate.coupling}<small>{Math.round(item.report.boundary_gap*100)}% cross-boundary</small></td>
        <td>{rate.signal}</td><td>{rate.support}<small>{item.report.future_pair_count.toLocaleString()} pairs</small></td>
        <td>{boards.length===0?<span className="metric-unavailable">No matching board</span>:<span>{boards.length} board project{boards.length===1?'':'s'}</span>}<small>{boards.length===0?'Protocol events unavailable':`${boards.reduce((total,board)=>total+board.records_scanned,0).toLocaleString()} records · ${boards.reduce((total,board)=>total+board.events.length,0)} event kinds`}</small></td>
        <td><button className="project-remove" onClick={()=>onRemove(key)} aria-label={`Remove ${item.report.repository}`}>Remove</button></td>
      </tr>})}</tbody></table></div>
  </section>
}
export function Experiment(){
  const [audit,setAudit]=useState<Audit>()
  const [url,setUrl]=useState('https://github.com/astral-sh/uv')
  const [saved,setSaved]=useState<Saved[]>(()=>{try{return z.array(savedSchema).max(12).parse(JSON.parse(localStorage.getItem('bb-experiment-projects')||'[]'))}catch{return []}})
  const [active,setActive]=useState('')
  const [busy,setBusy]=useState(false)
  const [error,setError]=useState('')
  useEffect(()=>{getAudit().then(setAudit).catch(e=>setError(e.message))},[])
  useEffect(()=>{localStorage.setItem('bb-experiment-projects',JSON.stringify(saved))},[saved])
  useEffect(()=>{if(!active&&saved[0])setActive(saved[0].report.repository+'@'+saved[0].report.head)},[active,saved])
  const report=saved.find(item=>item.report.repository+'@'+item.report.head===active)?.report
  const selected=saved.find(item=>item.report.repository+'@'+item.report.head===active)
  async function analyze(target:string,refresh=false){
    setBusy(true);setError('')
    try{const result=await clone(target,refresh);const key=result.repository+'@'+result.head
      setSaved(current=>[{url:target,analyzedAt:new Date().toISOString(),report:result},...current.filter(item=>item.report.repository+'@'+item.report.head!==key)].slice(0,12));setActive(key)
    }catch(e){setError(e instanceof Error?e.message:'Experiment failed.')}
    finally{setBusy(false)}
  }
  async function analyzeCurrent(){
    setBusy(true);setError('')
    try{const result=await analyzeLocal();const key=result.repository+'@'+result.head
      setSaved(current=>[{url:'local://'+result.repository,analyzedAt:new Date().toISOString(),report:result},...current.filter(item=>item.report.repository+'@'+item.report.head!==key)].slice(0,12));setActive(key)
    }catch(e){setError(e instanceof Error?e.message:'Local analysis failed.')}
    finally{setBusy(false)}
  }
  function run(event:FormEvent){event.preventDefault();void analyze(url.trim())}
  return <div className="experiment-page"><div className="experiment-title"><p className="eyebrow">A TESTABLE SURFACE HYPOTHESIS</p>
    <h1>Measure how projects change</h1>
    <p>Explore the observable signals, see how a repository rates on each one, and compare its surface map with later work.</p></div>
    {audit&&<Audit data={audit}/>}
    <section className="experiment-section">
      <p className="eyebrow">OPEN A REPOSITORY</p><h2>Clone a project with its full history</h2>
      <p className="experiment-intro">Studio reads Git history, static imports and declared manifests without building or executing the repository. Analyze the current local workspace or any HTTPS GitHub URL.</p>
      <form className="experiment-form" onSubmit={run}><label htmlFor="experiment-url">Repository URL</label>
        <div><input id="experiment-url" type="url" required value={url} onChange={e=>setUrl(e.target.value)} disabled={busy}/>
          <button type="submit" disabled={busy}>{busy?'Analyzing…':'Clone and analyze'}</button>
          <button type="button" className="secondary-btn" disabled={busy} onClick={()=>void analyzeCurrent()}>Analyze local repo</button></div>
      </form>
      {selected&&!selected.url.startsWith('local://')&&<div className="experiment-refresh"><span>Selected snapshot · {selected.report.head.slice(0,12)}</span><button type="button" disabled={busy} onClick={()=>void analyze(selected.url,true)}>Fetch latest and compare</button></div>}
      {error&&<p className="experiment-error" role="alert">{error}</p>}
    </section>
    <Comparison saved={saved} active={active} onOpen={setActive} onRemove={key=>{setSaved(current=>current.filter(item=>item.report.repository+'@'+item.report.head!==key));if(active===key)setActive('')}}/>
    {report&&<Analysis data={report}/>}
    <section className="experiment-section metric-catalogue"><p className="eyebrow">HOW TO READ THE RATINGS</p><h2>Metric catalogue</h2>
      <p className="experiment-intro">These are separate lenses, not a single project-quality score. High boundary coupling is a prompt to inspect the surface; it is not automatically a failing grade. Signal status compares historical co-change against the busy-file baseline. “Broad”, “Usable” and “Limited” sample labels use the visible thresholds below.</p>
      <div className="catalogue-grid"><div><b>Boundary coupling</b><p>Strong file pairs crossing the BotBoard module map, Cargo package or top-level directory boundary. The rate excludes pairs with an unmapped file; the report shows map coverage. Low &lt;15%; moderate 15–40%; high ≥40%.</p></div>
        <div><b>Co-change signal</b><p>“Ahead” means both recall and precision beat the busiest 10% of files; “behind” means both trail; otherwise mixed.</p></div>
        <div><b>Sample support</b><p>Broad: at least 100 usable commits and 1,000 holdout pairs. Usable: at least 30 commits and 100 pairs. Otherwise limited.</p></div>
        <div><b>BotBoard event observability</b><p>Studio matches board refs to source history and counts accepted event kinds. No matching board ref means unavailable, not zero activity.</p></div>
        <div><b>Repair-message proxy</b><p>Counts commit subjects beginning with fix, revert or bugfix. It is a label heuristic and does not establish a defect.</p></div></div>
    </section>
  </div>
}
