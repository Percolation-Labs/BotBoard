import {Coordinator} from './coordinator.tsx'
import {createContext,useLayoutEffect,type RefObject,useContext,useEffect,useRef,useState,type FormEvent,type ReactNode} from 'react'
import {cardSchema,type CardInput,type Item,type Snapshot} from '../schema.ts'
import {cardSeed,cardInfo,standingCheck,workCards,activeCheck,verificationIdle,type Screen} from './view.ts'

type Create = (card:CardInput,revision:number,requestId:string)=>Promise<void>
const Open=createContext<(item?:Item)=>void>(()=>{})

export function NewCard({item}:{item?:Item}) {
  const open=useContext(Open)
  return <button className="new-card" aria-label="New card" onClick={()=>open(item)}>New card</button>
}

type Intent={revision:number,item?:Item}

export function Intake({view,createCard,children}:{
  view?:Snapshot, createCard:Create, children:ReactNode
}){
  const [intent,set]=useState<Intent>()
  return <Open.Provider value={item=>view && !view.reader && set({item,revision:view.revision})}>
    {children}
    {intent && view && <Composer intent={intent} view={view} create={createCard} cancel={()=>set(undefined)}/>}
  </Open.Provider>
}

function Fields({item,modules}:{item?:Item;modules:{id:string;name:string}[]}){
  const seed=cardSeed(item,modules.map(module=>module.id))
  return <>
    <label>Title<input name="title" defaultValue={seed.title} maxLength={160} placeholder="Describe the outcome"/></label>
    <label>Card ID<input name="id" defaultValue={seed.id} maxLength={32} placeholder="short-lowercase-id"/></label>
    <fieldset><legend>Modules</legend>
      {modules.map(({id:m,name})=><label key={m}>
        <input type="checkbox" name="modules" value={m} defaultChecked={seed.modules.includes(m)}/>{name}
      </label>)}
    </fieldset>
    <label>Acceptance<textarea name="acceptance" defaultValue={seed.acceptance}
      maxLength={2048} rows={4} placeholder="What should someone be able to verify?"/></label>
  </>
}

function read(form:HTMLFormElement) {
  const data=new FormData(form)
  const result=cardSchema.safeParse({id:data.get('id'),title:data.get('title'),
    modules:data.getAll('modules'),acceptance:data.get('acceptance')})
  if(result.success)return result.data
  const key=result.error.issues[0].path[0]
  if(key==='id')throw new Error('Start the ID with a lowercase letter. Use only lowercase letters, digits and hyphens.')
  if(key==='modules')throw new Error('Choose at least one module.')
  throw new Error('Enter a nonempty '+String(key)+'.')
}

function Composer({intent,view,create,cancel}:{
  intent:Intent,view:Snapshot,create:Create,cancel:()=>void
}){
  const dialog=useRef<HTMLDialogElement>(null)
  const retry=useRef(new Map<string,string>())
  const [error,report]=useState('')
  const [pending,set]=useState(false)
  const [revision,review]=useState(intent.revision)
  const stale=revision!==view.revision
  useEffect(()=>{dialog.current?.showModal()},[])
  async function submit(e:FormEvent<HTMLFormElement>){
    e.preventDefault()
    if(pending || stale || view.reader) return
    try {
      const card=read(e.currentTarget)
      const key=JSON.stringify([revision,card])
      const id=retry.current.get(key) ?? crypto.randomUUID()
      retry.current.set(key,id)
      set(true)
      await create(card,revision,id)
      cancel()
    } catch(err) {
      report(err instanceof Error?err.message:'Check Cards before retrying.')
      set(false)
    }
  }
  return <dialog ref={dialog} aria-label="New card" onCancel={e=>pending?e.preventDefault():cancel()}>
    <form className="compose" onSubmit={submit}>
      <h2>New card</h2><p>Creates open, unassigned work in {view.project}.</p>
      {intent.item && <p className="origin">{intent.item.name} · {intent.item.summary}</p>}
      <Fields item={intent.item} modules={view.modules}/>
      {error && <p role="alert">{error}</p>}
      {!pending && stale && <Review view={view} renew={()=>{review(view.revision);report('')}}/>}
      <footer><button type="button" disabled={pending} onClick={cancel}>Cancel</button>
        <button className="submit" disabled={pending||stale||!!view.reader}>{pending?'Creating…':'Create card'}</button></footer>
    </form>
  </dialog>
}

function Review({view,renew}:{view:Snapshot,renew:()=>void}){
  return view.reader ? <p role="alert">Close the source reader before creating work.</p> :
    <p role="alert">The shared view changed. Review this card before submitting.
      <button type="button" onClick={renew}>Use current revision {view.commit.slice(0,8)}</button></p>
}

const titles={open:'Open',doing:'In progress',waiting:'Waiting',done:'Done',unknown:'Other'}
type State=keyof typeof titles
type Entry={item:Item,info:ReturnType<typeof cardInfo>}
type BoardProps=Screen & {controls:boolean,children:ReactNode,busy:boolean,warning:string}
const batch=12

const symbols: Record<string,string> = {
  online:'M3 12l4 0 3-8 4 16 3-8h4', offline:'M4 4l16 16M4 12h3m10 0h3',
  open:'M4 5h16v14H4zM4 13h5l1 2h4l1-2h5', doing:'M6 4l13 8-13 8z',
  waiting:'M8 5v14M16 5v14', done:'M4 12l5 5L20 6',
  unknown:'M8 3h8m-6 0v6l-6 10q0 2 2 2h12q2 0 2-2l-6-10V3M8 14h8',
  failed:'M6 6l12 12M6 18L18 6', unrecorded:'M12 3l10 17H2zM12 9v5m0 3v.2',
  draft:'M4 20l1-5L17 3l4 4L9 19zM14 6l4 4',
  commit:'M12 2v5m0 10v5M7 7h10v10H7z',
  activity:'M3 12h5l3-7 3 14 3-7h4',
  studio:'M3 4h18v16H3zM3 10h18m-7 0v10',
  domain:'M3 7l9-4 9 4-9 4zM3 12l9 4 9-4M3 17l9 4 9-4',
  canvas:'M4 5h16v12H4zM12 17v3m-4 0h8M8 9h3v4H8zM14 9h2m-2 4h2',
  voice:'M3 10v4m4-8v12m5-15v18m5-15v12m4-8v4',
  agent:'M4 7h16v12H4zM12 3v4m-4 5v2m8-2v2M2 11v4m20-4v4',
  forward:'M5 12h14m-6-6 6 6-6 6',
  clock:'M12 3a9 9 0 1 1-.01 0M12 7v5l4 2',
}
export function Icon({name,size=18}:{name:string,size?:number}){
  const key=name==='passed'?'done':name==='running'?'doing':name
  return <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true"
    stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
    <path d={Object.hasOwn(symbols,key)?symbols[key]:symbols.agent}/>
  </svg>
}

export function AssignmentState({card,view}:{card:Item,view:Snapshot}){
  if(!standingCheck(card)) return <StateLabel state={cardInfo(card).state}/>
  return <span className="check-state">
    {verificationIdle(card,view)? <><Icon name="unknown" size={17}/>No checks running</> :
      <><StateLabel state="doing"/>Running {activeCheck(view)?.checks[0]}</>}
  </span>
}

export function BoardStatus({view,send}:Screen){
  const card=view.items.find(standingCheck)
  return <div className="board-status">
    <Coordinator/>
    {card && <button className="ticket check-link" data-id={card.id} aria-haspopup="dialog"
      aria-pressed={view.selected===card.id} onClick={()=>send('show',card.id)}>
      <AssignmentState card={card} view={view}/>View checks <Icon name="forward" size={15}/>
    </button>}
  </div>
}

function StateLabel({state}:{state:string}) {
  if(state==='doing') return <span className="state doing" role="img" aria-label={titles.doing} title={titles.doing}>
    <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor"
      strokeWidth="3" strokeLinecap="round" aria-hidden="true">
      <path opacity=".2" d="M12 3a9 9 0 1 1-9 9"/>
      <path opacity=".55" d="M12 3a9 9 0 0 1 6.36 15.36"/>
      <path d="M12 3a9 9 0 0 1 9 9"/>
    </svg>
  </span>
  return <span className={'state '+state}><Icon name={state} size={16}/>{titles[state as State]}</span>
}

function Tile({entry,screen}:{entry:Entry,screen:Screen}) {
  const {item,info}=entry
  const date=info.updated && new Date(info.updated)
  const when=date && date.toLocaleString('en-GB',{day:'numeric',month:'short',hour:'2-digit',minute:'2-digit'})
  return <button className="ticket" data-id={item.id} aria-haspopup="dialog"
    aria-pressed={screen.view.selected===item.id} onClick={()=>screen.send('show',item.id)}>
    <span className="ticket-meta"><code>{info.id}</code><Icon name="forward" size={16}/></span>
    <strong>{item.name}</strong>
    {info.state!=='done' && <span className={'excerpt '+info.state}>{info.reason || info.acceptance}</span>}
    {info.modules.length>0 && <span className="ticket-tags">{info.modules.map(m=><span key={m} className={'tag '+m}>{m}</span>)}</span>}
    <span className="ticket-foot">
      <span className="owner">{info.owner ? <><Icon name="agent" size={16}/>{info.owner}</> : 'Unassigned'}</span>
      {when && <time dateTime={info.updated} title={'Last recorded activity · '+info.updated}>{when}</time>}
    </span>
  </button>
}

function Lane({state,rows,screen}:{state:State,rows:Entry[],screen:Screen}){
  return <section className="lane" data-state={state} aria-label={titles[state]}>
    <h3>{state==='doing' ?
      <span className="state" role="img" title={titles.doing} aria-label={titles.doing}><Icon name="doing"/>In progress</span> :
      <StateLabel state={state}/>}<span>{rows.length}</span></h3>
    <div className="pile">
      {rows.map(entry=><Tile key={entry.item.id} entry={entry} screen={screen}/>)}
      {!rows.length && <p className="vacant">{state==='open'?'No open cards':
        state==='waiting'?'No cards waiting':'No cards in progress'}</p>}
    </div>
  </section>
}

function Completed({rows,screen}:{rows:Entry[],screen:Screen}){
  const [expanded,toggle]=useState(false)
  const [page,go]=useState(0)
  const index=rows.findIndex(e=>e.item.id===screen.view.selected)
  const last=Math.max(0,Math.ceil(rows.length/batch)-1)
  const active=index<0?Math.min(page,last):Math.floor(index/batch)
  const start=active*batch
  useLayoutEffect(()=>{
    if(index>=0){toggle(true);go(Math.floor(index/batch))}
  },[index])
  const visible=expanded || index>=0
  return <section className="completed" data-state="done" aria-label="Done">
    <div className="done-bar">
      <button className="fold" aria-label="Done" aria-expanded={visible}
        aria-controls="finished" onClick={()=>toggle(!visible)}>
        <StateLabel state="done"/><span>{rows.length}</span>
        <svg width="16" height="16" viewBox="0 0 16 16" aria-hidden>
          <path d="m3 6 5 5 5-5" fill="none" stroke="currentColor" strokeWidth="1.6"/>
        </svg>
      </button>
      {visible && last>0 && <>
        <small aria-live="polite">{start+1}–{Math.min(rows.length,start+batch)} of {rows.length}</small>
        <button aria-label="Previous completed cards" disabled={!active} onClick={()=>go(active-1)}>‹</button>
        <button aria-label="Next completed cards" disabled={active===last} onClick={()=>go(active+1)}>›</button>
      </>}
    </div>
    <div id="finished" hidden={!visible} key={active}>
      {visible && rows.slice(start,start+batch).map(entry=><Tile key={entry.item.id} entry={entry} screen={screen}/>)}
      {!rows.length && <p>No completed cards</p>}
    </div>
  </section>
}

export function Drawer({screen,board,kind}:{screen:BoardProps,board:RefObject<HTMLElement|null>,kind:'agent'|'card'}){
  const label=kind==='agent'?'Agent details':'Card details'
  const tile=kind==='agent'?'.agent-card':'.ticket'
  const ref=useRef<HTMLDialogElement>(null)
  const {view,send}=screen
  const id=view.selected.startsWith(kind+'/') && !view.reader ? view.selected : ''
  const close=()=>!screen.busy && send('search',undefined,'@'+kind+'s')
  useLayoutEffect(()=>{
    const dialog=ref.current!
    // A streamed update can arrive while the board is still inert.
    if(screen.busy) return
    if(!id){
      if(dialog.open){
        dialog.close()
        const target=Array.from(board.current?.querySelectorAll<HTMLButtonElement>(tile)??[])
          .find(node=>node.dataset.id===dialog.dataset.previous)
        target?.focus({preventScroll:true})
        target?.scrollIntoView({block:'nearest',inline:'nearest'})
      }
      return
    }
    const selected=board.current?.querySelector(tile+'[aria-pressed=true]')
    selected?.scrollIntoView({block:'nearest',inline:'nearest'})
    dialog.dataset.previous=id
    if(!dialog.open)dialog.showModal()
    dialog.querySelector('button')?.focus({preventScroll:true})
  },[id,board,screen.busy,tile])
  return <dialog ref={ref} className="drawer" aria-label={label}
    onCancel={e=>{e.preventDefault();close()}}
    onClick={e=>{if(e.target===ref.current && e.clientX<e.currentTarget.getBoundingClientRect().left)close()}}>
    <div className="drawer-bar"><span>{label}</span>
      <button disabled={screen.busy} aria-label={"Close "+kind} onClick={close}>×</button>
    </div>
    {screen.warning && <p className="notice" role="alert">{screen.warning}</p>}
    {id && screen.children}
  </dialog>
}

export function Kanban(screen:BoardProps){
  const board=useRef<HTMLElement>(null)
  useLayoutEffect(()=>{
    const root=board.current!
    const lanes=root.querySelector<HTMLElement>('.lanes')!
    const current=root.querySelector<HTMLElement>('.lane:has(.ticket[aria-pressed=true])')
    const lane=current ?? root.querySelector<HTMLElement>('.lane:has(.ticket)')
    if(lane && lanes.scrollWidth>lanes.clientWidth) lanes.scrollLeft=lane.offsetLeft
  },[])
  const rows=workCards(screen.view).map(item=>({item,info:cardInfo(item)}))
  const lanes:State[]=['open','doing','waiting']
  if(rows.some(e=>e.info.state==='unknown'))lanes.push('unknown')
  const done=rows.filter(e=>e.info.state==='done')
  return <section className="kanban list" inert={screen.busy} ref={board} aria-label="Card board">
    <div className="board-bar"><h2 className="sr">Cards</h2><span>{rows.length-done.length} active</span>{screen.controls && <NewCard/>}</div>
    <BoardStatus {...screen}/>
    <div className="lanes">
      {lanes.map(state=><Lane key={state} state={state} screen={screen} rows={rows.filter(e=>e.info.state===state)}/>)}
    </div>
    <Completed rows={done} screen={screen}/>
    <Drawer kind="card" screen={screen} board={board}/>
  </section>
}
