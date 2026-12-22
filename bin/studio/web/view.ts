import {z} from 'zod'
import type { Item, Snapshot, Action } from "../schema.ts"

export type Send = (action: Action, target?: string, query?: string, base?: string) => void
export type Screen = { view: Snapshot; send: Send }
export function selected(view: Snapshot) {
  return view.items.find(item => item.id === view.selected)
}

export function related(items: Item[], focus: Item) {
  const card = (id:string) => id.startsWith('bb/') ? 'card/'+id.split('/')[2] : null
  return items.filter(i => card(focus.id)===i.id || card(i.id)===focus.id ||
    i.parent === focus.id ||
    i.from === focus.id || i.to === focus.id ||
    i.id === focus.parent || i.id === focus.from || i.id === focus.to)
}

export function matching(view: Snapshot) {
  const results = new Set(view.results)
  return view.mode === "search" || section(view.query) ? view.items.filter(i => results.has(i.id)) : view.items
}

export function visibleFocus(view: Snapshot) {
  const item = selected(view)
  return item?.kind === 'claim' ? item.parent : view.selected
}

export const labels = {
  passed: 'Passed', failed: 'Failed', unknown: 'Unchecked',
  unrecorded: 'Unrecorded', running: 'Running'
}

export function caption(item: Item) {
  if (isDraft(item)) return "Draft"
  return item.checks.length ? labels[item.status] : 'Read only'
}

export const sections = [
  {name:'Agents',query:'@agents',prefix:'agent/',label:'Agent',note:'Registered participants and assignments. Presence is unknown.'},
  {name:'Cards',query:'@cards',prefix:'card/',label:'Card',note:'Work, acceptance and evidence from BotBoard.'},
  {name:'Reviews',query:'@reviews',prefix:'review/',label:'Review',note:'Fast acknowledgements with detailed results from durable voice actions.'},
  {name:'Specs',query:'@specs',prefix:'spec/',label:'Spec',note:'Clause definitions from source history.'},
  {name:'Decisions',query:'@decisions',prefix:'decision/',label:'Decision',note:'Explicit decisions in Git history. PR reviews are separate.'},
  {name:"History",query:"@history",prefix:"commit/",label:"Commit",note:"Source history · newest first"},
  {name:'Experiment',query:'@experiment',prefix:'experiment/',label:'Experiment',note:'Historical surface analysis and event coverage'},
]

export function section(query:string) {
  return sections.find(s=>s.query===query.trim().toLowerCase())
}

export function work(item?:Item) {
  return sections.find(s=>item?.id.startsWith(s.prefix))
}

export function isDraft(item:Item) {
  return item.id.startsWith("draft/")
}

export function acceptance(detail:string) {
  const heading = "\nAcceptance\n"
  const index = detail.indexOf(heading)
  return index < 0 ? '' : detail.slice(index + heading.length)
}

export function testFile(path:string){
  return /(^|[./_-])(tests?|specs?|__tests__)([./_-]|$)/i.test(path)
}

export function splitDetail(text:string,heading:string){
  const marker = "\n"+heading+"\n"
  const offset=text.lastIndexOf(marker)
  if(offset<0) return {text,lines:[]}
  return {text:text.slice(0,offset),lines:text.slice(offset+marker.length).split("\n").filter(Boolean)}
}

export function cardSeed(item?:Item,modules?:string[]){
  if (!item || !isDraft(item)) return {title:'',id:'',acceptance:'',modules:[]}
  const id=item.id.replaceAll('draft/','').replaceAll(':','-').slice(0,32)
  const related=[item.module,item.from,item.to].filter((m):m is string=>Boolean(m))
  const choices=modules ? modules.filter(m=>related.includes(m)) : related.filter(m=>/^[a-z][a-z0-9-]{0,31}$/.test(m))
  return {
    id, title:(item.kind==='edge'?'Connect ':'Implement ')+item.name,
    acceptance:acceptance(item.detail), modules:choices.length ? choices : modules?.slice(0,1) ?? ['project']
  }
}

function lane(value:string){
  switch(value){
    case 'open': case 'doing': case 'waiting': case 'done': return value
    default: return 'unknown'
  }
}

// The server appends the newest observed board event to the summary, even
// for a finished card whose current owner is empty.
function activityDate(summary:string){
  const date=summary.match(/(?:^| · )(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:Z|[+-]\d\d:\d\d)) · /)?.[1]
  return date && Number.isFinite(Date.parse(date)) ? date : ''
}

export function cardInfo(item:Item){
  const state=lane(item.summary.split(' · ')[1]?.trim() ?? '')
  const updated=activityDate(item.summary)
  const detail=updated ? splitDetail(item.detail,'Recent activity').text : item.detail
  const header=detail.split('\n')[0]
  const scope=header.startsWith('BotBoard · ') ? header.split(' · ')[2] : ''
  const modules=(scope ?? '').split(',').map(m=>m.trim()).filter(Boolean)
  const id=item.id.startsWith('card/') ? item.id.slice(5) : ''
  const owner=item.parent.startsWith('agent/') ? item.parent.slice(6) : ''
  const marker='\nAcceptance\n'
  const offset=detail.indexOf(marker)
  const body=offset<0 ? '' : detail.slice(offset+marker.length)
  const acceptance=body.replace(/\nRecorded checks \(up to six\)\n(?:[^\n]+ · (?:passed|failed|skipped) · [a-f0-9]{40}\n?)+$/,'')
  const reason=state==='waiting' ?
    detail.match(/^[^\n]*\nwaiting · ([\s\S]*?)(?=\nAttempt |\nAcceptance\n|$)/)?.[1] ?? '' : ''
  return {state,id,owner,reason,acceptance,updated,modules}
}


export function commitInfo(item?:Item) {
  const sha=item?.id.startsWith('commit/') ? item.id.slice(7) : ''
  const fields=sha ? item?.summary.split(' · ') ?? [] : []
  const raw=fields[1] ?? ''
  const date=/^\d{4}-\d\d-\d\dT/.test(raw) && Number.isFinite(Date.parse(raw)) ? raw : ''
  const author=fields.slice(2,-1).join(' · ')
  return {sha,date,author,agent:fields.length>=4 ? fields.at(-1) ?? '' : ''}
}

export function recordPreview(item:Item) {
  if(item.id.startsWith('spec/')) return item.summary
  if(item.id.startsWith('decision/'))
    return item.detail.split('\n')[0].replace(/^Decision:\s*/,'')
  const {text,lines}=splitDetail(item.detail,'Changed files')
  const acceptance=text.split('\n').find(line=>line.startsWith('Acceptance:'))
  return acceptance?.slice(11).trim() || lines.slice(0,3).join(' · ') || 'No changed files'
}

const instant=z.iso.datetime({offset:true})
const identifier=z.string().min(1)
export const coordinatorSchema=z.object({
  checkedAt:instant,
  state:z.enum(['running','error']),
  ready:z.array(identifier),
  waiting:z.array(z.object({card:identifier,reason:z.string().min(1)})),
  last:z.object({card:identifier,agent:identifier,at:instant}).nullable()
})
export type Pulse=z.infer<typeof coordinatorSchema>

export function pulseState(data:Pulse,now:number) {
  return now-Date.parse(data.checkedAt)>20_000 ? 'stale' : data.state
}

// The runner keeps this holding between checks so it can record evidence.
export function standingCheck(card:Item){
  return card.id==='card/exercise' && cardInfo(card).state==='doing' && card.parent==='agent/studio'
}

export function workCards(view:Snapshot){
  return view.items.filter(i=>i.id.startsWith('card/') && !standingCheck(i))
}

export function activeCheck(view:Snapshot){
  return view.items.find(i=>i.checks.length>0 && i.status==='running')
}

export function verificationIdle(card:Item,view:Snapshot){
  return standingCheck(card) && !activeCheck(view)
}

export type RecordSection = typeof sections[number]
export function recordSection(query:string) {
  const group=section(query)
  return group && ['@history','@specs','@decisions'].includes(group.query) ? group : undefined
}

// CANVAS-14. Each row is counted once per category, even for multi-file commits.
export function recordOverview(view:Snapshot,group:RecordSection) {
  const byId=new Map(view.items.map(i=>[i.id,i]))
  const items=view.items.filter(i=>i.id.startsWith(group.prefix))
  const dates:number[]=[], revisions=new Set<string>(), agents=new Set<string>()
  const files=new Set<string>(), linked=new Set<string>()
  const categories=new Map<string,Item[]>()
  const history=group.query==='@history', specs=group.query==='@specs'
  for (const item of items){
    const sha=item.id.split('/')[1]
    const {date,agent}=commitInfo(byId.get('commit/'+sha))
    if (date) dates.push(Date.parse(date))
    if (agent && agent!=='—') agents.add(agent)
    revisions.add(sha)
    const card=byId.get(item.parent)
    if(card) linked.add(card.id)
    const names=new Set<string>()
    if(history){
      for(const file of splitDetail(item.detail,'Changed files').lines){
        files.add(file)
        names.add(file.includes('/')?file.split('/')[0]+'/':'Root files')
      }
      if(!names.size) names.add('No mapped files')
    }else if(specs){
      names.add(/^Clause:\s*([A-Za-z][\w-]*?)-\d+\b/.exec(item.detail)?.[1] ?? 'Other clauses')
    }else names.add(card?.name || item.parent.slice(5) || 'No linked card')
    for(const name of names){
      const rows=categories.get(name) ?? []
      rows.push(item)
      categories.set(name,rows)
    }
  }
  const metrics=history ? [['Mapped files',files.size],['Agents',agents.size]] :
    specs ? [['Families',categories.size],['Source commits',revisions.size]] :
      [['Linked cards',linked.size],['Agents',agents.size]]
  return {items,metrics,trend:activity(dates),
    heading:history?'Changed areas':specs?'Clause families':'Work behind decisions',
    categories:[...categories].sort(([a,x],[b,y])=>y.length-x.length || a.localeCompare(b))}
}

function activity(dates:number[]){
  if(!dates.length) return null
  let min=dates[0],max=min
  for(const at of dates){min=Math.min(min,at);max=Math.max(max,at)}
  const hour=3600000
  const hours=(max-min)/hour
  const step=[1,2,3,6,12,24,48,72,168,336,720].find(n=>hours<=n*9) ?? Math.ceil(hours/240)*24
  const width=step*hour
  const start=Math.floor(min/width)*width
  const counts=Array<number>(Math.floor((max-start)/width)+1).fill(0)
  dates.forEach(at=>counts[Math.floor((at-start)/width)]++)
  const date=new Intl.DateTimeFormat('en-GB',{month:'short',day:'numeric',timeZone:'UTC',
    ...(step<24?{hour:'2-digit',minute:'2-digit'}:{year:'numeric'})})
  const bars=counts.map((value,i)=>({value,label:date.format(start+i*width)}))
  const interval=step===1?'Hourly':step<24?step+' hours':step===24?'Daily':step/24+' days'
  return {bars,peak:Math.max(...counts),interval}
}
