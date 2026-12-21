import {Icon} from './cards.tsx'
import { useEffect, useRef, useState } from "react"
import {
  ReactFlow, useReactFlow, Handle, Position, BaseEdge, EdgeLabelRenderer, getBezierPath,
  MarkerType, Controls, type NodeProps, type Node,
  type EdgeProps, type Edge
} from '@xyflow/react'
import type { Item } from '../schema.ts'
import { isDraft, caption, visibleFocus, type Screen } from './view.ts'
import '@xyflow/react/dist/style.css'
import './map.css'

type Data = {item:Item, active:boolean, canExpand:boolean, choose:()=>void, expand:()=>void}

function Module({data:{item,active,canExpand,choose,expand},targetPosition:dataTarget=Position.Left,sourcePosition:dataSource=Position.Right}: NodeProps<Node<Data>>) {
  return <>
    <Handle type="target" position={dataTarget}/>
    <div className="module nodrag nopan" data-id={item.id}>
      <button onClick={choose} aria-pressed={active} className="module-main">
        <svg width="27" height="27" viewBox="0 0 24 24" fill="none" stroke="currentColor" aria-hidden>
          <path d={item.id===item.module ? "M12 2 22 7 12 12 2 7Z M2 12 12 17 22 12 M2 17 12 22 22 17" : "M4 4h16v16H4zM8 8h8M8 12h8M8 16h5"}/>
        </svg>
        <span>{item.name}<small>{caption(item)}</small></span>
      </button>
      {canExpand && <button className="module-open" onClick={expand} aria-label={'Open '+item.name} title={'Open '+item.name}>
        <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" aria-hidden>
          <path d="M5 12h14m-6-6 6 6-6 6"/>
        </svg>
      </button>}
    </div>
    <Handle type="source" position={dataSource}/>
  </>
}

function Crossing(props: EdgeProps<Edge<Data>>) {
  const [path,x,y] = getBezierPath(props)
  if (!props.data) return null
  const {item,active,choose} = props.data
  const value = <Icon name={isDraft(item)?"draft":item.status} size={23}/>
  return <>
    <BaseEdge path={path} markerEnd={props.markerEnd} interactionWidth={44}
      style={{strokeDasharray:isDraft(item)?"6 5":undefined,stroke:isDraft(item)?"var(--warning)":active?'var(--accent)':'var(--map-edge)',strokeWidth:active?3:2}}/>
    <EdgeLabelRenderer>
      <button className={'crossing nodrag nopan ' + item.status} aria-pressed={active}
        title={item.name + ' · ' + caption(item)} aria-label={item.name + ' · ' + caption(item)}
        data-id={item.id} onClick={choose}
        style={{transform:'translate(-50%, -50%) translate('+x+'px, '+y+'px)'}}>
        {value}
      </button>
    </EdgeLabelRenderer>
  </>
}

const nodeTypes = {surface: Module}
const edgeTypes = {use: Crossing}

function position(index:number, portrait:boolean) {
  const columns=portrait?1:3
  const columnPitch=portrait?252:338
  const rowPitch=portrait?170:198
  return {x:(index%columns)*columnPitch,y:Math.floor(index/columns)*rowPitch}
}

function trail(items:Item[],scope:string) {
  const result:Item[]=[]
  let item=items.find(row=>row.id===scope)
  while(item?.kind==='node'){
    result.unshift(item)
    item=items.find(row=>row.id===item?.parent)
  }
  return result
}

function ResizeFit({portrait}:{portrait:boolean}){
  const anchor = useRef<HTMLSpanElement>(null)
  const {fitView} = useReactFlow()
  useEffect(()=>{
    const graph = anchor.current?.closest(".graph")
    if (!graph) return
    const observer = new ResizeObserver(()=>{void fitView({padding:portrait?14:32,maxZoom:1.12})})
    observer.observe(graph)
    return ()=>observer.disconnect()
  },[fitView,portrait])
  return <span ref={anchor} hidden/>
}

function FitScreen({portrait}:{portrait:boolean}){
  const {fitView}=useReactFlow()
  return <button className="fit-screen nodrag nopan" onClick={()=>void fitView({padding:portrait?14:32,minZoom:0.12,maxZoom:1.12})}
    aria-label="Fit to screen" title="Fit to screen">
    <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" aria-hidden>
      <path d="M8 3H5a2 2 0 0 0-2 2v3m13-5h3a2 2 0 0 1 2 2v3M3 16v3a2 2 0 0 0 2 2h3m13-5v3a2 2 0 0 1-2 2h-3"/>
    </svg>
  </button>
}

export function Graph({view,send,controls}:Screen & {controls:boolean}) {
  const [portrait,setPortrait] = useState(window.innerWidth<720)
  useEffect(()=>{
    const change = ()=>setPortrait(window.innerWidth<720)
    window.addEventListener("resize",change)
    return ()=>window.removeEventListener("resize",change)
  },[])
  const focus = visibleFocus(view)
  const children=view.items.filter(i=>i.kind==='node' && i.parent===view.scope)
    .sort((a,b)=>a.id.localeCompare(b.id))
  const visible=new Set(children.map(i=>i.id))
  const edges=view.items.filter(i=>i.kind==='edge' && visible.has(i.from) && visible.has(i.to))
  const data = (item:Item) => ({
    item, active:item.id === focus,
    canExpand:view.items.some(row=>row.kind==='node' && row.parent===item.id),
    choose:()=>send('show',item.id), expand:()=>send('expand',item.id)
  })
  const nodes = children
    .sort((a,b)=>Number(isDraft(a))-Number(isDraft(b))).map((item,index)=>({
    id:item.id,type:'surface',position:position(index,portrait),
    initialWidth:226,initialHeight:76,
    sourcePosition:portrait?Position.Bottom:Position.Right,
    targetPosition:portrait?Position.Top:Position.Left,data:data(item),focusable:false
  }))
  const links = edges.map(item=>({
    id:item.id,source:item.from,target:item.to,type:'use',data:data(item),focusable:false,
    markerEnd:{type:MarkerType.ArrowClosed,color:'var(--map-edge)',width:14,height:14}
  }))
  const crumbs=trail(view.items,view.scope)
  return <div className="graph">
    <div className="maptitle">
      <nav aria-label="Schematic location"><button onClick={()=>send('context','')}>{view.project}</button>
        {crumbs.map((item,index)=><span key={item.id}><span aria-hidden="true">›</span>
          <button onClick={()=>index===crumbs.length-1?send('show',item.id):send('context',item.id)}>{item.name}</button>
        </span>)}</nav>
      <span>{nodes.length} components · {links.length} connections</span><code>{view.commit.slice(0,8)}</code>
    </div>
    <ReactFlow key={String(portrait)+":"+view.scope+":"+nodes.length} nodes={nodes} edges={links} nodeTypes={nodeTypes} edgeTypes={edgeTypes}
      onEdgeClick={(_,edge)=>send('show',edge.id)} nodesConnectable={false}
      elementsSelectable={false} nodesDraggable={false} fitView minZoom={0.12}
      maxZoom={2} fitViewOptions={{padding:portrait?14:32,minZoom:0.12,maxZoom:1.12}} zoomOnDoubleClick={false}>
      <ResizeFit portrait={portrait}/>
      <FitScreen portrait={portrait}/>
      {controls && <Controls showInteractive={false} showFitView={false} orientation="horizontal"/>}
    </ReactFlow>
    <span className="legend"><Icon name="unknown"/> Unchecked <Icon name="passed"/> Passed <Icon name="failed"/> Failed</span>
  </div>
}
