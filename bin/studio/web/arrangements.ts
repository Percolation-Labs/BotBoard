import type {Item} from '../schema.ts'

export type Arrangement='grid'|'tiers'|'flow'|'verticals'|'aspects'|'weight'

export type Weight={subnodes:number,descendants:number,depth:number}
export type ResolvedEdge={item:Item,from:string,to:string}
export type GroupLane={id:string,label:string,detail:string,tone:string,x:number,y:number,width:number}
export type NodePlacement={x:number,y:number,tone?:string,badge?:string}

export const ARRANGEMENTS:ReadonlyArray<{id:Arrangement,label:string,title:string}>=[
  {id:'grid',label:'Grid',title:'Default generic grid layout'},
  {id:'tiers',label:'Tiers',title:'Stack horizontally by topological dependency tier'},
  {id:'flow',label:'Flow',title:'Left-to-right topological pipeline flow'},
  {id:'verticals',label:'Verticals',title:'Group into vertical columns by domain family'},
  {id:'aspects',label:'Aspects',title:'Band by graph role: entrypoints, facades, and high fan-in aspects'},
  {id:'weight',label:'Weight',title:'Band by subtree nesting depth and descendant count'},
]

const PALETTE=['#0d9488','#2563eb','#7c3aed','#d97706','#059669','#e11d48','#0284c7','#64748b']
const COL_STEP=360
const ROW_STEP=216
const LANE_GAP=64
const LANE_HEADER_H=34

function titleCase(s:string) {
  return s.replace(/[-_]+/g,' ').replace(/\b\w/g,c=>c.toUpperCase())
}

function computeDepths(ids:string[],edges:ResolvedEdge[]) {
  const out=new Map<string,string[]>(ids.map(id=>[id,[]]))
  for(const e of edges) out.get(e.from)?.push(e.to)
  const memo=new Map<string,number>()
  const dfs=(id:string,visiting:Set<string>):number=>{
    const hit=memo.get(id)
    if(hit!==undefined) return hit
    if(visiting.has(id)) return 0
    visiting.add(id)
    let best=0
    for(const next of out.get(id) ?? []) best=Math.max(best,1+dfs(next,visiting))
    visiting.delete(id)
    memo.set(id,best)
    return best
  }
  for(const id of ids) dfs(id,new Set())
  return memo
}

function verticalKey(item:Item) {
  const leaf=item.id.includes('/') ? item.id.split('/').pop()! : item.id
  const head=leaf.split('-')[0] ?? leaf
  if(head==='domain') return 'billing'
  return head
}

function packHorizontalLanes(
  groups:Array<{id:string,label:string,tone:string,items:Item[],badge:(i:Item)=>string}>,
  maxPerRow:number,
):{placements:Map<string,NodePlacement>,lanes:GroupLane[]} {
  const placements=new Map<string,NodePlacement>()
  const lanes:GroupLane[]=[]
  let y=0
  for(const g of groups) {
    if(g.items.length===0) continue
    const cols=Math.min(Math.max(1,maxPerRow),g.items.length)
    lanes.push({
      id:`lane:${g.id}`,
      label:g.label,
      detail:`${g.items.length} ${g.items.length===1?'surface':'surfaces'}`,
      tone:g.tone,
      x:0,
      y,
      width:Math.max(260,(cols-1)*COL_STEP+260),
    })
    y+=LANE_HEADER_H+10
    g.items.forEach((item,idx)=>{
      const col=idx%cols
      const row=Math.floor(idx/cols)
      placements.set(item.id,{
        x:col*COL_STEP,
        y:y+row*ROW_STEP,
        tone:g.tone,
        badge:g.badge(item),
      })
    })
    const rows=Math.ceil(g.items.length/cols)
    y+=rows*ROW_STEP+LANE_GAP-56
  }
  return {placements,lanes}
}

export function arrangeGraph(
  mode:Arrangement,
  children:Item[],
  edges:ResolvedEdge[],
  weights:Map<string,Weight>,
  columns:number,
):{placements:Map<string,NodePlacement>,lanes:GroupLane[]} {
  if(mode==='grid') {
    const placements=new Map<string,NodePlacement>()
    children.forEach((item,index)=>{
      placements.set(item.id,{x:(index%columns)*430,y:Math.floor(index/columns)*260})
    })
    return {placements,lanes:[]}
  }

  const ids=children.map(c=>c.id)
  const fanIn=new Map<string,number>(ids.map(id=>[id,0]))
  const fanOut=new Map<string,number>(ids.map(id=>[id,0]))
  for(const e of edges) {
    fanOut.set(e.from,(fanOut.get(e.from) ?? 0)+1)
    fanIn.set(e.to,(fanIn.get(e.to) ?? 0)+1)
  }

  if(mode==='tiers') {
    const depths=computeDepths(ids,edges)
    const maxDepth=Math.max(0,...depths.values())
    const byTier=new Map<number,Item[]>()
    for(const item of children) {
      const d=depths.get(item.id) ?? 0
      const list=byTier.get(d) ?? []
      list.push(item)
      byTier.set(d,list)
    }
    const tierKeys=[...byTier.keys()].sort((a,b)=>b-a)
    const groups=tierKeys.map((d,idx)=>{
      const role=d===0?'Foundation':d===maxDepth && maxDepth>0?'Ingress / Top':'Layer '+d
      return {
        id:`tier-${d}`,
        label:`Tier ${d} · ${role}`,
        tone:PALETTE[idx%PALETTE.length]!,
        items:(byTier.get(d) ?? []).sort((a,b)=>a.id.localeCompare(b.id)),
        badge:()=>`T${d}`,
      }
    })
    return packHorizontalLanes(groups,Math.max(3,columns))
  }

  if(mode==='flow') {
    const depths=computeDepths(ids,edges)
    const maxDepth=Math.max(0,...depths.values())
    const byTier=new Map<number,Item[]>()
    for(const item of children) {
      const d=depths.get(item.id) ?? 0
      const list=byTier.get(d) ?? []
      list.push(item)
      byTier.set(d,list)
    }
    const order=Array.from({length:maxDepth+1},(_,i)=>maxDepth-i).filter(d=>(byTier.get(d)?.length ?? 0)>0)
    const placements=new Map<string,NodePlacement>()
    const lanes:GroupLane[]=[]
    const CARD_W=260
    const FLOW_COL_STEP=CARD_W+160
    order.forEach((d,colIdx)=>{
      const items=(byTier.get(d) ?? []).sort((a,b)=>a.id.localeCompare(b.id))
      const tone=PALETTE[colIdx%PALETTE.length]!
      const role=d===0?'Foundation':d===maxDepth && maxDepth>0?'Ingress':'Layer '+d
      const x=colIdx*FLOW_COL_STEP
      lanes.push({
        id:`lane:flow-${d}`,
        label:`Tier ${d} · ${role}`,
        detail:`${items.length} ${items.length===1?'surface':'surfaces'}`,
        tone,
        x,
        y:0,
        width:CARD_W,
      })
      items.forEach((item,rowIdx)=>{
        placements.set(item.id,{
          x,
          y:LANE_HEADER_H+16+rowIdx*ROW_STEP,
          tone,
          badge:`T${d}`,
        })
      })
    })
    return {placements,lanes}
  }

  if(mode==='verticals') {
    const byFamily=new Map<string,Item[]>()
    for(const item of children) {
      const key=verticalKey(item)
      const list=byFamily.get(key) ?? []
      list.push(item)
      byFamily.set(key,list)
    }
    const families=[...byFamily.entries()].sort((a,b)=>b[1].length-a[1].length || a[0].localeCompare(b[0]))
    const depths=computeDepths(ids,edges)
    const placements=new Map<string,NodePlacement>()
    const lanes:GroupLane[]=[]
    families.forEach(([fam,items],colIdx)=>{
      const tone=PALETTE[colIdx%PALETTE.length]!
      const label=titleCase(fam)
      const x=colIdx*310
      lanes.push({
        id:`lane:v-${fam}`,
        label,
        detail:`${items.length} ${items.length===1?'surface':'surfaces'}`,
        tone,
        x,
        y:0,
        width:260,
      })
      const sorted=[...items].sort((a,b)=>(depths.get(b.id) ?? 0)-(depths.get(a.id) ?? 0) || a.id.localeCompare(b.id))
      sorted.forEach((item,rowIdx)=>{
        placements.set(item.id,{x,y:LANE_HEADER_H+16+rowIdx*208,tone,badge:label})
      })
    })
    return {placements,lanes}
  }

  if(mode==='aspects') {
    const entrypoints:Item[]=[],facades:Item[]=[],shared:Item[]=[],standalone:Item[]=[]
    for(const item of children) {
      const fi=fanIn.get(item.id) ?? 0
      const fo=fanOut.get(item.id) ?? 0
      if(fi===0 && fo===0) standalone.push(item)
      else if(fi>=2 || (fi>0 && fo===0)) shared.push(item)
      else if(fi===0 && fo>0) entrypoints.push(item)
      else facades.push(item)
    }
    shared.sort((a,b)=>(fanIn.get(b.id) ?? 0)-(fanIn.get(a.id) ?? 0))
    return packHorizontalLanes([
      {id:'entry',label:'Entrypoints & Consumers',tone:'#0d9488',items:entrypoints,badge:i=>`out:${fanOut.get(i.id)??0}`},
      {id:'facade',label:'Facades & Orchestrators',tone:'#2563eb',items:facades,badge:i=>`in:${fanIn.get(i.id)??0} · out:${fanOut.get(i.id)??0}`},
      {id:'aspect',label:'Shared Aspects & Foundations',tone:'#d97706',items:shared,badge:i=>`shared · ${fanIn.get(i.id)??0} in`},
      {id:'solo',label:'Standalone / Project',tone:'#64748b',items:standalone,badge:()=>'standalone'},
    ],Math.max(3,columns))
  }

  // mode === 'weight'
  const deep:Item[]=[],nested:Item[]=[],leaves:Item[]=[]
  for(const item of children) {
    const w=weights.get(item.id) ?? {subnodes:0,descendants:0,depth:0}
    if(w.depth>=2) deep.push(item)
    else if(w.subnodes>0) nested.push(item)
    else leaves.push(item)
  }
  const byWeight=(a:Item,b:Item)=>(weights.get(b.id)?.descendants ?? 0)-(weights.get(a.id)?.descendants ?? 0) || (b.files?.length ?? 0)-(a.files?.length ?? 0)
  deep.sort(byWeight); nested.sort(byWeight); leaves.sort(byWeight)
  return packHorizontalLanes([
    {id:'deep',label:'Deeply Nested Subsystems (3–4 Levels)',tone:'#7c3aed',items:deep,badge:i=>`L${(weights.get(i.id)?.depth ?? 0)+1} · ${weights.get(i.id)?.descendants ?? 0}d`},
    {id:'nested',label:'Nested Subsystems (2 Levels)',tone:'#2563eb',items:nested,badge:i=>`L2 · ${weights.get(i.id)?.subnodes ?? 0}s`},
    {id:'leaf',label:'Leaf Surfaces',tone:'#64748b',items:leaves,badge:i=>`${(i.files ?? []).length}f`},
  ],Math.max(3,columns))
}
