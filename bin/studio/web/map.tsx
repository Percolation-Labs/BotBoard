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
const card={width:260,height:152}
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
function Crossing(props:EdgeProps<Edge<Data>>) {
  const [path,x,y]=getBezierPath(props)
  if(!props.data) return null
  const {item,active,autoChecks,manualChecks,choose}=props.data
  const state=isDraft(item)?'draft':item.status
  const risks=item.risks??[]
  const unguarded=risks.length>0 && item.checks.length===0
  const layerHint=autoChecks>0 && manualChecks>0 ? `${autoChecks} auto · ${manualChecks} manual`
    : manualChecks>0 ? `${manualChecks} manual`
    : autoChecks>0 ? `${autoChecks} auto` : ''
  const sub=layerHint ? `${caption(item)} · ${layerHint}` : (unguarded ? 'Unguarded' : caption(item))
  return <>
    <BaseEdge path={path} markerEnd={props.markerEnd} interactionWidth={44}
      style={{strokeDasharray:state==='draft'?'6 5':state==='unrecorded'?'3 5':undefined,
        stroke:active?'var(--accent)':unguarded?'var(--warning)':`var(--edge-${state},var(--map-edge))`,strokeWidth:active?2.5:1.6}}/>
    <EdgeLabelRenderer>
      <button className={'crossing nodrag nopan '+state+(unguarded?' unguarded':'')} aria-pressed={active}
        title={[item.name,sub,...risks].join(' · ')} aria-label={item.name+' · '+sub} data-id={item.id} onClick={choose}
        style={{transform:`translate(-50%, -50%) translate(${x}px, ${y}px)`}}>
        <Icon name={state} size={16}/><span><strong>{item.name}</strong><small>{sub}</small>
          {risks.length>0 && <em className={'risk-pill'+(unguarded?' is-unguarded':'')}>⚠ {risks.length} {risks.length===1?'risk':'risks'}</em>}
        </span>
      </button>
    </EdgeLabelRenderer>
  </>
}
const nodeTypes={surface:Module,lane:LaneHeader},edgeTypes={use:Crossing}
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
    const timer=window.setTimeout(()=>{
      for(const id of nodeIds) updateNodeInternals(id)
      requestAnimationFrame(()=>{void fitView({padding:0.08,minZoom:0.08,maxZoom:1})})
    },60)
    return ()=>clearTimeout(timer)
  },[fitView,updateNodeInternals,ready,trigger])
  useEffect(()=>{
    const viewport=anchor.current?.closest('.map-viewport')
    if(!viewport) return
    const observer=new ResizeObserver(()=>{void fitView({padding:0.08,minZoom:0.08,maxZoom:1})})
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
  const nodes=[...laneNodes,...surfaceNodes]
  const positions=new Map(surfaceNodes.map(node=>[node.id,node.position]))
  const links=resolvedEdges.map(({item,from:src,to:dst})=>{
    const from=positions.get(src)!,to=positions.get(dst)!
    const vertical=from.y!==to.y
    const source=vertical?(from.y<to.y?'bottom':'top'):(from.x<to.x?'right':'left')
    const target=vertical?(from.y<to.y?'top':'bottom'):(from.x<to.x?'left':'right')
    return {id:item.id,source:src,target:dst,type:'use',data:data(item),focusable:false,
      sourceHandle:'out-'+source,targetHandle:'in-'+target,
      markerEnd:{type:MarkerType.ArrowClosed,color:'var(--map-edge)',width:16,height:16}}
  })
  const viewKey=view.scope+':'+arrangement+':'+columns+':'+nodes.map(n=>`${n.id}@${n.position.x},${n.position.y}`).join('|')+':'+links.length
  const surfaceIds=surfaceNodes.map(n=>n.id)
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
