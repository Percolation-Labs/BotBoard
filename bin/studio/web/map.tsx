import {Icon} from './cards.tsx'
import {Fragment,useEffect,useRef,useState,type CSSProperties} from 'react'
import {
  ReactFlow,ReactFlowProvider,useReactFlow,useNodesInitialized,useUpdateNodeInternals,Handle,Position,BaseEdge,EdgeLabelRenderer,getBezierPath,
  MarkerType,type NodeProps,type Node,type EdgeProps,type Edge
} from '@xyflow/react'
import type {CheckInfo,Item} from '../schema.ts'
import {isDraft,caption,visibleFocus,type Screen} from './view.ts'
import {
  ARRANGEMENTS,arrangeGraph,type Arrangement,type GroupLane,type ResolvedEdge,type Weight
} from './arrangements.ts'
import '@xyflow/react/dist/style.css'
import './map.css'

type Data={item:Item,active:boolean,canExpand:boolean,weight?:Weight,tone?:string,badge?:string,autoChecks:number,manualChecks:number,choose:()=>void,expand:()=>void}
type LaneData={lane:GroupLane}
type PortData={externalId:string,name:string,direction:'in'|'out',active:boolean,state?:string,summary?:string,choose:()=>void,enter:()=>void}
type HandleSide='top'|'right'|'bottom'|'left'
const card={width:260,height:152}
const portCard={width:210,height:78}
function weightLabel(w?:Weight) {
  if(!w || w.subnodes===0) return ''
  return w.descendants>w.subnodes
    ? `${w.subnodes} sub · ${w.descendants} desc`
    : `${w.subnodes} ${w.subnodes===1?'subnode':'subnodes'}`
}
function LaneHeader({data:{lane}}:NodeProps<Node<LaneData>>) {
  return <div className="lane-header" style={{width:lane.width,'--lane-tone':lane.tone} as CSSProperties}>
    <span className="lane-dot" aria-hidden="true"/>
    <strong>{lane.label}</strong>
    <span>{lane.detail}</span>
  </div>
}
function Module({data:{item,active,canExpand,weight,tone,badge,choose,expand}}:NodeProps<Node<Data>>) {
  const nested=weight && weight.descendants>0 ? (weight.depth>=2?'deep':'shallow') : undefined
  const wText=weightLabel(weight)
  const wTitle=weight && weight.subnodes>0
    ? `${weight.subnodes} direct ${weight.subnodes===1?'subnode':'subnodes'} · ${weight.descendants} total ${weight.descendants===1?'descendant':'descendants'} · ${weight.depth+1} levels`
    : undefined
  const style=tone ? ({'--arr-tone':tone} as CSSProperties) : undefined
  return <>
    {[Position.Top,Position.Right,Position.Bottom,Position.Left].map(position=><Fragment key={position}>
      <Handle type="source" position={position} id={'out-'+position}/><Handle type="target" position={position} id={'in-'+position}/>
    </Fragment>)}
    <div className="module nodrag nopan" data-id={item.id} data-state={isDraft(item)?'draft':item.status} data-nested={nested} data-arranged={tone?'true':undefined} style={style}>
      <button onClick={choose} aria-pressed={active} className="module-main">
        <span className="module-heading"><svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" aria-hidden="true">
          <path d={item.id===item.module?'M12 3 21 8 12 13 3 8Z M3 12l9 5 9-5M3 16l9 5 9-5':'M5 3h10l4 4v14H5zM15 3v5h4M8 12h8M8 16h5'}/>
        </svg><strong>{item.name}</strong>{badge && <em className="module-badge">{badge}</em>}</span>
        <span className="module-description">{item.summary || 'No description recorded.'}</span>
        <span className="module-meta">
          <span>{(item.files??[]).length} {(item.files??[]).length===1?'file':'files'}</span>
          {wText && <span className="module-weight" title={wTitle}>{wText}</span>}
          {(item.risks??[]).length>0 && <span className="risk-pill" title={item.risks.join(' · ')}>⚠ {item.risks.length} {item.risks.length===1?'risk':'risks'}</span>}
          <span>{caption(item)}</span>
        </span>
      </button>
      {canExpand && <button className="module-open" onClick={expand} aria-label={'Open '+item.name} title={wTitle ? 'Open '+item.name+' ('+wTitle+')' : 'Open '+item.name}>
        Explore <Icon name="forward" size={15}/>
      </button>}
    </div>
  </>
}
function Port({data:{externalId,name,direction,active,state,summary,choose,enter}}:NodeProps<Node<PortData>>) {
  return <>
    {[Position.Top,Position.Right,Position.Bottom,Position.Left].map(position=><Fragment key={position}>
      <Handle type="source" position={position} id={'out-'+position}/><Handle type="target" position={position} id={'in-'+position}/>
    </Fragment>)}
    <button type="button" className={'port-node nodrag nopan is-'+direction} data-id={externalId} data-direction={direction} data-state={state}
      aria-pressed={active} title={summary ? `${name} · ${summary}` : `${name} · External boundary`}
      onClick={choose} onDoubleClick={enter}>
      <span className="port-badge">{direction==='in' ? '← Incoming' : 'Outgoing →'}</span>
      <strong className="port-title">{name}</strong>
      <span className="port-subtitle">External boundary</span>
    </button>
  </>
}
function Crossing(props:EdgeProps<Edge<Data>>) {
  const [path,x,y]=getBezierPath(props)
  if(!props.data) return null
  const {item,active,autoChecks,manualChecks,choose}=props.data
  const state=isDraft(item)?'draft':item.status
  const edgeKind=item.edgeKind ?? ''
  const risks=item.risks??[]
  const unguarded=risks.length>0 && item.checks.length===0
  const layerHint=autoChecks>0 && manualChecks>0 ? `${autoChecks} auto · ${manualChecks} manual`
    : manualChecks>0 ? `${manualChecks} manual`
    : autoChecks>0 ? `${autoChecks} auto` : ''
  const sub=layerHint ? `${caption(item)} · ${layerHint}` : (unguarded ? 'Unguarded' : caption(item))
  const strokeDasharray=state==='draft'?'6 5'
    : edgeKind==='async'?'8 4'
    : edgeKind==='ui'?'3 4'
    : edgeKind==='aspect'?'2 4'
    : state==='unrecorded'?'3 5':undefined
  const strokeWidth=active?(edgeKind==='data'?2.9:2.5):(edgeKind==='data'?2.3:1.6)
  return <>
    <BaseEdge path={path} markerEnd={props.markerEnd} interactionWidth={44}
      style={{strokeDasharray,
        stroke:active?'var(--accent)':unguarded?'var(--warning)':`var(--edge-${state},var(--map-edge))`,strokeWidth}}/>
    <EdgeLabelRenderer>
      <button className={'crossing nodrag nopan '+state+(unguarded?' unguarded':'')+(edgeKind?' has-kind':'')} aria-pressed={active}
        title={[item.name,edgeKind,sub,...risks].filter(Boolean).join(' · ')}
        aria-label={[item.name,edgeKind,sub].filter(Boolean).join(' · ')} data-id={item.id} onClick={choose}
        style={{transform:`translate(-50%, -50%) translate(${x}px, ${y}px)`}}>
        <Icon name={state} size={16}/><span>
          <span className="crossing-head">
            <strong>{item.name}</strong>
            {edgeKind && <span className={`edge-kind-pill kind-${edgeKind}`}>{edgeKind}</span>}
          </span>
          <small>{sub}</small>
          {risks.length>0 && <em className={'risk-pill'+(unguarded?' is-unguarded':'')}>⚠ {risks.length} {risks.length===1?'risk':'risks'}</em>}
        </span>
      </button>
    </EdgeLabelRenderer>
  </>
}
const nodeTypes={surface:Module,lane:LaneHeader,port:Port},edgeTypes={use:Crossing}
function trail(items:Item[],scope:string) {
  const result:Item[]=[]
  let item=items.find(row=>row.id===scope)
  while(item?.kind==='node'){result.unshift(item);item=items.find(row=>row.id===item?.parent)}
  return result
}
function ResizeFit({trigger,nodeIds}:{trigger:string,nodeIds:string[]}) {
  const anchor=useRef<HTMLSpanElement>(null)
  const {fitView}=useReactFlow()
  const updateNodeInternals=useUpdateNodeInternals()
  const ready=useNodesInitialized()
  useEffect(()=>{
    if(!ready) return
    const runFit=()=>{
      for(const id of nodeIds) updateNodeInternals(id)
      requestAnimationFrame(()=>{void fitView({padding:0.12,minZoom:0.08,maxZoom:1})})
    }
    const timer=window.setTimeout(runFit,60)
    const settle=window.setTimeout(()=>{void fitView({padding:0.12,minZoom:0.08,maxZoom:1})},220)
    return ()=>{clearTimeout(timer);clearTimeout(settle)}
  },[fitView,updateNodeInternals,ready,trigger])
  useEffect(()=>{
    const viewport=anchor.current?.closest('.map-viewport')
    if(!viewport) return
    const observer=new ResizeObserver(()=>{void fitView({padding:0.12,minZoom:0.08,maxZoom:1})})
    observer.observe(viewport)
    return ()=>observer.disconnect()
  },[fitView])
  return <span ref={anchor} hidden/>
}
function MapControls({controls}:{controls:boolean}) {
  const {fitView,zoomIn,zoomOut}=useReactFlow()
  return <footer className="map-footer">
    <span className="legend"><Icon name="unknown"/> Unchecked <Icon name="passed"/> Passed <Icon name="failed"/> Failed</span>
    <div className="map-actions">
      {controls && <><button aria-label="Zoom out" onClick={()=>void zoomOut()}>−</button><button aria-label="Zoom in" onClick={()=>void zoomIn()}>+</button></>}
      <button className="fit-screen" onClick={()=>void fitView({padding:32,minZoom:0.12,maxZoom:1})} aria-label="Fit to screen">Fit to screen <Icon name="forward" size={14}/></button>
    </div>
  </footer>
}
function StoryBeat({view}:{view:Screen['view']}) {
  const drafts=view.items.filter(isDraft)
  const idle=/^Choose a module or a? ?crossing\.?$/i.test(view.message.trim())
  const risks=view.items.reduce((sum,i)=>sum+(i.risks??[]).length,0)
  const unguarded=view.items.filter(i=>(i.risks??[]).length>0 && i.checks.length===0).length
  if (!drafts.length && idle && !risks) return null
  return <div className={'story-beat'+(drafts.length?' has-drafts':'')}>
    {drafts.length>0 && <span className="beat-pill is-draft">Draft evolution · {drafts.length} staged</span>}
    {risks>0 && <span className={'beat-pill'+(unguarded?' is-risk':'')}>⚠ {risks} boundary {risks===1?'risk':'risks'}{unguarded?` · ${unguarded} unguarded`:''}</span>}
    {!idle && <span className="beat-message">{view.message}</span>}
  </div>
}
function MapHeading({view,send,count,edges,descendants,arrangement,onArrange}:Screen & {count:number,edges:number,descendants:number,arrangement:Arrangement,onArrange:(a:Arrangement)=>void}) {
  const crumbs=trail(view.items,view.scope)
  return <>
    <div className="maptitle">
      <nav aria-label="Schematic location"><button onClick={()=>send('context','')}>{view.project}</button>
        {crumbs.map((item,index)=><span key={item.id}><span aria-hidden="true">/</span>
          <button onClick={()=>index===crumbs.length-1?send('show',item.id):send('context',item.id)}>{item.name}</button>
        </span>)}</nav>
      <div className="arrangement-bar" role="group" aria-label="Map arrangement">
        {ARRANGEMENTS.map(a=><button key={a.id} type="button" title={a.title}
          aria-pressed={arrangement===a.id} className={arrangement===a.id?'is-active':undefined}
          onClick={()=>onArrange(a.id)}>{a.label}</button>)}
      </div>
      <span>{count} components{descendants>0?` · ${descendants} descendants`:''} · {edges} connections</span><code>{view.commit.slice(0,8)}</code>
    </div>
    <StoryBeat view={view}/>
  </>
}
function computeWeights(items:Item[]) {
  const byParent=new Map<string,string[]>()
  const parentOf=new Map<string,string>()
  for(const item of items) {
    if(item.kind!=='node') continue
    parentOf.set(item.id,item.parent)
    const list=byParent.get(item.parent) ?? []
    list.push(item.id)
    byParent.set(item.parent,list)
  }
  const memo=new Map<string,Weight>()
  const walk=(id:string,seen:Set<string>):Weight=>{
    const hit=memo.get(id)
    if(hit) return hit
    if(seen.has(id)) return {subnodes:0,descendants:0,depth:0}
    seen.add(id)
    const kids=byParent.get(id) ?? []
    let descendants=0,depth=0
    for(const k of kids) {
      const w=walk(k,seen)
      descendants+=1+w.descendants
      depth=Math.max(depth,1+w.depth)
    }
    seen.delete(id)
    const res={subnodes:kids.length,descendants,depth}
    memo.set(id,res)
    return res
  }
  for(const id of parentOf.keys()) walk(id,new Set())
  return {weights:memo,parentOf}
}
function visibleAncestor(id:string,visible:Set<string>,parentOf:Map<string,string>) {
  let cur:string|undefined=id
  const seen=new Set<string>()
  while(cur && !seen.has(cur)) {
    if(visible.has(cur)) return cur
    seen.add(cur)
    cur=parentOf.get(cur)
  }
  return ''
}
function inSubtree(id:string,scope:string,parentOf:Map<string,string>) {
  let cur:string|undefined=id
  const seen=new Set<string>()
  while(cur && !seen.has(cur)) {
    if(cur===scope) return true
    seen.add(cur)
    cur=parentOf.get(cur)
  }
  return false
}
function handles(
  from:{x:number,y:number},
  to:{x:number,y:number},
  arrangement:Arrangement,
  forceHorizontal=false,
):{source:HandleSide,target:HandleSide} {
  const dx=to.x-from.x
  const dy=to.y-from.y
  const horizontal=forceHorizontal || (arrangement==='flow' ? dx!==0 : Math.abs(dx)>=Math.abs(dy))
  if(horizontal) {
    return dx>=0 ? {source:'right',target:'left'} : {source:'left',target:'right'}
  }
  return dy>=0 ? {source:'bottom',target:'top'} : {source:'top',target:'bottom'}
}
export function Graph({view,send,controls}:Screen & {controls:boolean}) {
  const root=useRef<HTMLDivElement>(null)
  const [width,setWidth]=useState(900)
  const arrangement:Arrangement=view.arrangement ?? 'grid'
  const setArrangement=(next:Arrangement)=>send('arrange',next)
  useEffect(()=>{
    const el=root.current
    if(!el) return
    const observer=new ResizeObserver(([entry])=>setWidth(entry.contentRect.width))
    observer.observe(el)
    return ()=>observer.disconnect()
  },[])
  const columns=width<560?1:width<1180?2:3
  const focus=visibleFocus(view)
  const {weights,parentOf}=computeWeights(view.items)
  const children=view.items.filter(i=>i.kind==='node' && i.parent===view.scope)
    .sort((a,b)=>Number(isDraft(a))-Number(isDraft(b)) || a.id.localeCompare(b.id))
  const visible=new Set(children.map(i=>i.id))
  const directEdges=view.items.filter(i=>i.kind==='edge' && visible.has(i.from) && visible.has(i.to))
  const coveredPairs=new Set(directEdges.map(e=>`${e.from}->${e.to}`))
  const resolvedEdges:ResolvedEdge[]=directEdges.map(item=>({item,from:item.from,to:item.to}))
  for(const item of view.items) {
    if(item.kind!=='edge') continue
    if(visible.has(item.from) && visible.has(item.to)) continue
    const from=visibleAncestor(item.from,visible,parentOf)
    const to=visibleAncestor(item.to,visible,parentOf)
    if(!from || !to || from===to) continue
    const pair=`${from}->${to}`
    if(coveredPairs.has(pair)) continue
    coveredPairs.add(pair)
    resolvedEdges.push({item,from,to})
  }
  const {placements,lanes}=arrangeGraph(arrangement,children,resolvedEdges,weights,columns)
  const totalDescendants=children.reduce((sum,c)=>sum+(weights.get(c.id)?.descendants ?? 0),0)
  const checkByName=new Map<string,CheckInfo>((view.checks??[]).map(c=>[c.name,c]))
  const data=(item:Item)=>{
    const p=placements.get(item.id)
    let autoChecks=0,manualChecks=0
    for(const name of item.checks) {
      const info=checkByName.get(name)
      if(info && !info.auto) manualChecks++
      else autoChecks++
    }
    return {item,active:item.id===focus,weight:weights.get(item.id),tone:p?.tone,badge:p?.badge,
      autoChecks,manualChecks,
      canExpand:(weights.get(item.id)?.subnodes ?? 0)>0,
      choose:()=>send('show',item.id),expand:()=>send('expand',item.id)}
  }
  const surfaceNodes:Node[] = children.map((item,index)=>{
    const p=placements.get(item.id) ?? {x:(index%columns)*430,y:Math.floor(index/columns)*260}
    return {
      id:item.id,type:'surface',position:{x:p.x,y:p.y},
      width:card.width,height:card.height,
      initialWidth:card.width,initialHeight:card.height,sourcePosition:columns===1?Position.Bottom:Position.Right,
      targetPosition:columns===1?Position.Top:Position.Left,data:data(item),focusable:false
    }
  })
  const laneNodes:Node[] = lanes.map(lane=>({
    id:lane.id,type:'lane',position:{x:lane.x,y:lane.y},
    width:lane.width,height:34,
    initialWidth:lane.width,initialHeight:34,data:{lane},
    selectable:false,draggable:false,focusable:false,
  }))
  const nodeById=new Map<string,Item>(view.items.filter(i=>i.kind==='node').map(i=>[i.id,i]))
  const portNodes:Node[]=[]
  const portEdges:ResolvedEdge[]=[]
  if(view.scope!=='' && surfaceNodes.length>0) {
    const internalIn=new Map<string,number>(children.map(c=>[c.id,0]))
    const internalOut=new Map<string,number>(children.map(c=>[c.id,0]))
    for(const e of resolvedEdges) {
      internalOut.set(e.from,(internalOut.get(e.from) ?? 0)+1)
      internalIn.set(e.to,(internalIn.get(e.to) ?? 0)+1)
    }
    const posOf=new Map(surfaceNodes.map(n=>[n.id,n.position]))
    const fallbackIn=[...children].sort((a,b)=>
      (internalIn.get(a.id) ?? 0)-(internalIn.get(b.id) ?? 0) ||
      (internalOut.get(b.id) ?? 0)-(internalOut.get(a.id) ?? 0) ||
      (posOf.get(a.id)?.x ?? 0)-(posOf.get(b.id)?.x ?? 0) ||
      (posOf.get(a.id)?.y ?? 0)-(posOf.get(b.id)?.y ?? 0)
    )[0]!.id
    const fallbackOut=[...children].sort((a,b)=>
      (internalOut.get(a.id) ?? 0)-(internalOut.get(b.id) ?? 0) ||
      (internalIn.get(b.id) ?? 0)-(internalIn.get(a.id) ?? 0) ||
      (posOf.get(b.id)?.x ?? 0)-(posOf.get(a.id)?.x ?? 0) ||
      (posOf.get(b.id)?.y ?? 0)-(posOf.get(a.id)?.y ?? 0)
    )[0]!.id

    type CrossingCandidate={item:Item,direction:'in'|'out',externalId:string,insideId:string,isScopeFallback:boolean}
    const candidates:CrossingCandidate[]=[]
    for(const item of view.items) {
      if(item.kind!=='edge' || !item.from || !item.to) continue
      const fromInside=inSubtree(item.from,view.scope,parentOf)
      const toInside=inSubtree(item.to,view.scope,parentOf)
      if(fromInside===toInside) continue
      if(!fromInside && toInside) {
        const mapped=visibleAncestor(item.to,visible,parentOf)
        candidates.push({item,direction:'in',externalId:item.from,insideId:mapped || fallbackIn,isScopeFallback:!mapped})
      } else {
        const mapped=visibleAncestor(item.from,visible,parentOf)
        candidates.push({item,direction:'out',externalId:item.to,insideId:mapped || fallbackOut,isScopeFallback:!mapped})
      }
    }
    candidates.sort((a,b)=>Number(a.isScopeFallback)-Number(b.isScopeFallback) || a.item.id.localeCompare(b.item.id))

    const portPairs=new Set<string>()
    const inTargets=new Map<string,number[]>()
    const outSources=new Map<string,number[]>()
    for(const c of candidates) {
      const portId=`port/${c.direction}/${c.externalId}`
      const from=c.direction==='in'?portId:c.insideId
      const to=c.direction==='in'?c.insideId:portId
      const pair=`${from}->${to}`
      if(portPairs.has(pair)) continue
      portPairs.add(pair)
      portEdges.push({item:c.item,from,to})
      const insideY=posOf.get(c.insideId)?.y ?? 0
      const bucket=c.direction==='in'?inTargets:outSources
      const ys=bucket.get(c.externalId) ?? []
      ys.push(insideY)
      bucket.set(c.externalId,ys)
    }

    const shiftX=inTargets.size>0 ? portCard.width+150 : 0
    if(shiftX>0) {
      for(const n of surfaceNodes) n.position={x:n.position.x+shiftX,y:n.position.y}
      for(const n of laneNodes) n.position={x:n.position.x+shiftX,y:n.position.y}
    }

    const xs=[...surfaceNodes.map(n=>n.position.x),...laneNodes.map(n=>n.position.x)]
    const rightXs=[
      ...surfaceNodes.map(n=>n.position.x+(n.width ?? card.width)),
      ...laneNodes.map(n=>n.position.x+(n.width ?? 0)),
    ]
    const minX=Math.min(...xs)
    const maxX=Math.max(...rightXs)
    const minY=Math.min(...surfaceNodes.map(n=>n.position.y))
    const maxY=Math.max(...surfaceNodes.map(n=>n.position.y+(n.height ?? card.height)))
    const centerY=(minY+maxY)/2
    const portStep=portCard.height+28

    const placePorts=(entries:Map<string,number[]>,direction:'in'|'out',x:number)=>{
      const ordered=[...entries.entries()].sort(([idA,ysA],[idB,ysB])=>{
        const avgA=ysA.reduce((s,v)=>s+v,0)/ysA.length
        const avgB=ysB.reduce((s,v)=>s+v,0)/ysB.length
        return avgA-avgB || idA.localeCompare(idB)
      })
      if(ordered.length===0) return
      const totalH=(ordered.length-1)*portStep+portCard.height
      const startY=Math.round(centerY-totalH/2)
      ordered.forEach(([externalId],idx)=>{
        const ext=nodeById.get(externalId)
        const state=ext ? (isDraft(ext)?'draft':ext.status) : undefined
        portNodes.push({
          id:`port/${direction}/${externalId}`,
          type:'port',
          position:{x,y:startY+idx*portStep},
          width:portCard.width,
          height:portCard.height,
          initialWidth:portCard.width,
          initialHeight:portCard.height,
          sourcePosition:Position.Right,
          targetPosition:Position.Left,
          data:{
            externalId,
            name:ext?.name || externalId,
            direction,
            active:externalId===focus,
            state,
            summary:ext?.summary || undefined,
            choose:()=>send('show',externalId),
            enter:()=>send('context',externalId),
          } satisfies PortData,
          focusable:false,
        })
      })
    }

    placePorts(inTargets,'in',Math.max(0,minX-portCard.width-150))
    placePorts(outSources,'out',maxX+150)
  }
  const nodes=[...laneNodes,...portNodes,...surfaceNodes]
  const positions=new Map([...surfaceNodes,...portNodes].map(node=>[node.id,node.position]))
  const portIds=new Set(portNodes.map(n=>n.id))
  const links=[...resolvedEdges,...portEdges].map(({item,from:src,to:dst})=>{
    const from=positions.get(src)!,to=positions.get(dst)!
    const isPortLink=portIds.has(src) || portIds.has(dst)
    const {source,target}=handles(from,to,arrangement,isPortLink)
    return {id:item.id,source:src,target:dst,type:'use',data:data(item),focusable:false,
      sourceHandle:'out-'+source,targetHandle:'in-'+target,
      markerEnd:{type:MarkerType.ArrowClosed,color:'var(--map-edge)',width:16,height:16}}
  })
  const viewKey=view.scope+':'+arrangement+':'+columns+':'+nodes.map(n=>`${n.id}@${n.position.x},${n.position.y}`).join('|')+':'+links.length
  const surfaceIds=[...surfaceNodes.map(n=>n.id),...portNodes.map(n=>n.id)]
  return <div className="graph" ref={root}>
    <ReactFlowProvider>
      <MapHeading view={view} send={send} count={surfaceNodes.length} edges={links.length} descendants={totalDescendants} arrangement={arrangement} onArrange={setArrangement}/>
      <div className="map-viewport">
        <ReactFlow nodes={nodes} edges={links} nodeTypes={nodeTypes} edgeTypes={edgeTypes}
          onEdgeClick={(_,edge)=>send('show',edge.id)} nodesConnectable={false} elementsSelectable={false}
          nodesDraggable={false} fitView minZoom={0.08} maxZoom={2} fitViewOptions={{padding:0.12,minZoom:0.08,maxZoom:1}} zoomOnDoubleClick={false}>
          <ResizeFit trigger={viewKey} nodeIds={surfaceIds}/>
        </ReactFlow>
      </div>
      <MapControls controls={controls}/>
    </ReactFlowProvider>
  </div>
}
