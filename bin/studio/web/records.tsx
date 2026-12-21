import {useState,useRef,useLayoutEffect,type ReactNode} from "react"
import type {Item} from "../schema.ts"
import {commitInfo,recordPreview,recordOverview,type RecordSection,type Screen} from "./view.ts"
const shortDate=new Intl.DateTimeFormat("en-GB",{day:"numeric",month:"short",year:"numeric"})

function RecordList({items,view,send}:Screen & {items:Item[]}){
  const commits=new Map(view.items.filter(i=>i.id.startsWith('commit/')).map(i=>[i.id,i]))
  return <div className="choices">
    {items.map(item=>{
      const sha=item.id.split('/')[1]
      const {date,author,agent}=commitInfo(commits.get('commit/'+sha))
      return <button key={item.id} data-id={item.id} className="choice record-row"
        aria-pressed={view.selected===item.id} onClick={()=>send('show',item.id)}>
        <span className="record-symbol" aria-hidden="true"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.4"><path d="M5 3h10l4 4v14H5zM15 3v5h4M8 12h8M8 16h6"/></svg></span>
        <span className="record-copy">
          <strong>{item.name}</strong>
          <span className="record-preview">{recordPreview(item)}</span>
          <span className="record-byline">
            <code title={sha}>{sha.slice(0,8)}</code>
            {date && <time dateTime={date} title={date}>{shortDate.format(new Date(date))}</time>}
            <span>{agent && agent!=='—' ? agent : author}</span>
          </span>
        </span>
        <span className="record-arrow" aria-hidden="true">→</span>
      </button>
    })}
  </div>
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

function useRecordNavigation(visible:boolean,busy:boolean){
  const list=useRef<HTMLElement>(null)
  const detail=useRef<HTMLElement>(null)
  const saved=useRef<{id:string,top:number,y:number,opened:boolean}|null>(null)
  useLayoutEffect(()=>{
    const el=list.current, mark=saved.current
    if(busy || !el || !mark) return
    if(!visible){
      if(!mark.opened){
        detail.current?.focus({preventScroll:true})
        if(window.innerWidth<=1000) detail.current?.scrollIntoView({block:"start"})
        mark.opened=true
      }
      return
    }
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

  const remember=(id:string)=>{
    if(list.current) saved.current={id,top:list.current.scrollTop,y:window.scrollY,opened:false}
  }
  return {list,detail,remember}
}

type RecordProps=Screen & {visible:boolean,busy:boolean,group:RecordSection,children?:ReactNode}
export function Records({view,send,visible,busy,group,children}:RecordProps){
  const [filter,setFilter]=useState('')
  const {list,detail,remember}=useRecordNavigation(visible,busy)
  const model=recordOverview(view,group)
  const subset=model.categories.find(([key])=>key===filter)?.[1]
  function choose(key:string){
    setFilter(key===filter?'':key)
    if(list.current){
      list.current.scrollTop=0
      if(window.innerWidth<=720) list.current.scrollIntoView({block:'start'})
    }
  }
  return <div className={"records"+(children?" has-detail":"")} inert={busy}>
    <div className="record-index">
    <section className="card list" ref={list}>
      <div className="listhead"><h2 className="sr">{group.name}</h2><span>{(subset??model.items).length}</span></div>
      {subset ? <button className="clear-group" onClick={()=>choose('')} aria-label={'Clear filter '+filter}>
        {filter}<span aria-hidden="true">×</span></button> : <p className="note">{group.note}</p>}
      {!model.items.length && <p>No {group.name.toLowerCase()} in this snapshot.</p>}
      <RecordList items={subset??model.items} view={view} send={(_,id)=>{
        if(id) remember(id)
        send('show',id)
      }}/>
    </section>
    </div>
    <section ref={detail} tabIndex={-1} className="record-detail" aria-label={group.label+" details"}>{children || <OverviewPanel model={model} filter={filter} choose={choose} group={group}/>}</section>
  </div>
}
