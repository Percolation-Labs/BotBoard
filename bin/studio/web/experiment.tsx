import {useEffect, useState, type FormEvent} from 'react'
import {z} from 'zod'
import './experiment.css'

const event=z.object({kind:z.string(),count:z.int().nonnegative()})
const auditSchema=z.object({board:z.string(),project:z.string(),events:z.array(event),
  unavailable:z.array(z.string()),derived:z.array(z.string()),records_scanned:z.int(),truncated:z.boolean(),
  agent_models:z.object({declared:z.int(),undeclared:z.int(),agents:z.array(z.object({agent:z.string(),model:z.string()}))})})
const recall=z.object({predicted:z.int().nonnegative(),hits:z.int().nonnegative(),of:z.int().nonnegative(),fraction:z.number(),precision:z.number()})
const touch=z.object({commits:z.int().nonnegative(),of:z.int().nonnegative(),fraction:z.number()})
const reportSchema=z.object({repository:z.string(),head:z.string(),commits:z.int(),commits_used:z.int(),
  excluded_commits:z.int(),excluded_by_rule:z.object({no_source_files:z.int(),more_than_40_source_paths:z.int(),noise_subject:z.int()}),
  source_files:z.int(),cargo_packages:z.int(),strong_pairs:z.int(),
  cross_directory_pairs:z.int(),boundary_gap:z.number(),boundary_basis:z.string(),dependency_basis:z.string(),future_pair_count:z.int(),
  prediction:z.object({cochange_map:recall,busy_files:recall,cargo_dependencies:recall}),
  fix_proxy:z.object({candidate_fix_or_revert_commits:z.int(),touching_cross_boundary_linked_files:touch,touching_busy_files:touch}),
  noise_rules:z.array(z.string()),sample_window:z.string(),packages:z.array(z.string())})
type Audit=z.infer<typeof auditSchema>
type Report=z.infer<typeof reportSchema>

async function getAudit():Promise<Audit>{
  const response=await fetch('/v1/experiment/self',{cache:'no-store'})
  if(!response.ok) throw new Error('Could not read the BotBoard event history.')
  return auditSchema.parse(await response.json())
}
async function clone(url:string):Promise<Report>{
  const response=await fetch('/v1/experiment/clone',{method:'POST',headers:{'X-Studio':'1','Content-Type':'application/json'},
    body:JSON.stringify({url}),signal:AbortSignal.timeout(240000)})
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
function Audit({data}:{data:Audit}){
  return <section className="experiment-section">
    <div className="experiment-heading"><div><p className="eyebrow">BOTBOARD · OBSERVED EVENTS</p><h2>What the board can measure</h2></div>
      <code>{data.board.slice(0,12)}</code></div>
    <p className="experiment-intro">Counts are read from {data.records_scanned.toLocaleString()} board records on this project. Older records are classified from their stored request.{data.truncated?' The scan reached its 10,000-record limit.':''}</p>
    <div className="event-grid">{data.events.map(row=><div key={row.kind}><code>{row.kind}</code><b>{row.count}</b></div>)}</div>
    <div className="experiment-columns"><div><h3>Model declarations</h3><p>{data.agent_models.declared} declared · {data.agent_models.undeclared} undeclared. Labels are self-reported and do not authenticate the runtime.</p></div>
      <div><h3>Can derive from Git</h3><ul>{data.derived.map(x=><li key={x}>{x}</li>)}</ul></div>
      <div><h3>Not recorded by the protocol</h3><ul>{data.unavailable.map(x=><li key={x}>{x}</li>)}</ul></div></div>
  </section>
}
function Analysis({data}:{data:Report}){
  return <section className="experiment-section">
    <div className="experiment-heading"><div><p className="eyebrow">FULL HISTORY · FIRST-PARENT TIMELINE</p><h2>{data.repository}</h2></div><code>{data.head.slice(0,12)}</code></div>
    <p className="experiment-intro">{data.sample_window}. Commits label coordination demand here; they do not establish defects or conflicts.</p>
    <div className="experiment-stats"><div><b>{data.commits.toLocaleString()}</b><span>commits read</span></div>
      <div><b>{data.source_files.toLocaleString()}</b><span>source files</span></div>
      <div><b>{data.strong_pairs.toLocaleString()}</b><span>strong file pairs</span></div>
      <div><b>{Math.round(data.boundary_gap*100)}%</b><span>strong pairs across declared boundaries</span></div></div>
    <p className="experiment-intro">Boundary basis: {data.boundary_basis}. Import baseline: {data.dependency_basis}. Prediction candidate counts differ, so these coverage rates screen hypotheses; they do not rank a winning model.</p>
    <h3>Out-of-time coordination signal</h3>
    <p className="experiment-intro">Share of future co-changing file pairs seen in each earlier signal. Cargo dependencies form the declared package graph for this sample. Future co-change is a coordination proxy, not an observed defect.</p>
    <div className="experiment-rates"><Rate label="Co-change map" value={data.prediction.cochange_map}/>
      <Rate label="Busy files" value={data.prediction.busy_files}/><Rate label="Cargo dependencies" value={data.prediction.cargo_dependencies}/></div>
    <div className="experiment-columns"><div><h3>Sample</h3><p>{data.commits_used.toLocaleString()} commits kept · {data.excluded_commits.toLocaleString()} excluded · {data.cargo_packages} Cargo packages.</p>
      <p>{data.excluded_by_rule.no_source_files.toLocaleString()} had no selected source paths · {data.excluded_by_rule.more_than_40_source_paths.toLocaleString()} were large changes · {data.excluded_by_rule.noise_subject.toLocaleString()} matched noise labels.</p></div>
      <div><h3>Noise rules</h3><ul>{data.noise_rules.map(x=><li key={x}>{x}</li>)}</ul></div></div>
    <div className="experiment-columns"><div><h3>Possible repair signals</h3><p>{data.fix_proxy.candidate_fix_or_revert_commits.toLocaleString()} holdout commits have a fix or revert subject. This message heuristic is not verified defect data.</p></div>
      <div><h3>Files touched by candidate repairs</h3><p>{Math.round(data.fix_proxy.touching_cross_boundary_linked_files.fraction*100)}% touched historically linked cross-boundary files · {Math.round(data.fix_proxy.touching_busy_files.fraction*100)}% touched busy files.</p></div></div>
    <details><summary>Packages in sample</summary><p>{data.packages.join(' · ')||'No Cargo packages found.'}</p></details>
  </section>
}
export function Experiment(){
  const [audit,setAudit]=useState<Audit>()
  const [url,setUrl]=useState('https://github.com/astral-sh/uv')
  const [report,setReport]=useState<Report>()
  const [busy,setBusy]=useState(false)
  const [error,setError]=useState('')
  useEffect(()=>{getAudit().then(setAudit).catch(e=>setError(e.message))},[])
  async function run(event:FormEvent){
    event.preventDefault();setBusy(true);setError('');setReport(undefined)
    try{setReport(await clone(url.trim()))}catch(e){setError(e instanceof Error?e.message:'Experiment failed.')}
    finally{setBusy(false)}
  }
  return <div className="experiment-page"><div className="experiment-title"><p className="eyebrow">A TESTABLE SURFACE HYPOTHESIS</p>
    <h1>Do change boundaries follow the work?</h1>
    <p>Compare repository structure with historical co-change, then ask whether the earlier map predicts where files will change together later.</p></div>
    {audit&&<Audit data={audit}/>}
    <section className="experiment-section">
      <p className="eyebrow">REPOSITORY EXPERIMENT</p><h2>Clone a project with its full history</h2>
      <p className="experiment-intro">Studio reads Git history and Cargo manifests. It does not build or run the cloned project. Only HTTPS GitHub repository URLs are accepted.</p>
      <form className="experiment-form" onSubmit={run}><label htmlFor="experiment-url">Repository URL</label>
        <div><input id="experiment-url" type="url" required value={url} onChange={e=>setUrl(e.target.value)} disabled={busy}/>
          <button type="submit" disabled={busy}>{busy?'Cloning and analyzing…':'Clone and analyze'}</button></div>
      </form>
      {error&&<p className="experiment-error" role="alert">{error}</p>}
      {report&&<Analysis data={report}/>}
    </section>
  </div>
}
