import {useEffect,useState} from 'react'
import {coordinatorSchema,pulseState,type Pulse} from './view.ts'

type Report={state:'checking'|'offline'|'running'|'stale'|'error',data?:Pulse}

function useCoordinator(){
  const [report,setReport]=useState<Report>({state:'checking'})
  useEffect(()=>{
    const controller=new AbortController()
    let expiry:number
    async function check(){
      try {
        const signal=AbortSignal.any([controller.signal,AbortSignal.timeout(4500)])
        const response=await fetch('/v1/coordinator',{cache:'no-store',signal})
        if(!response.ok) throw new Error('Unavailable')
        const raw:unknown=await response.json()
        if(raw && typeof raw==='object' && 'state' in raw && (raw as {state?:unknown}).state==='offline'){
          if(controller.signal.aborted) return
          clearTimeout(expiry)
          setReport(previous=>({state:'offline',data:previous.data}))
          return
        }
        const data=coordinatorSchema.parse(raw)
        if(controller.signal.aborted) return
        clearTimeout(expiry)
        const state=pulseState(data,Date.now())
        setReport({state,data})
        if(state!=='stale'){
          expiry=window.setTimeout(()=>setReport({state:'stale',data}),
            Date.parse(data.checkedAt)+20_001-Date.now())
        }
      } catch {
        if(controller.signal.aborted) return
        clearTimeout(expiry)
        setReport(previous=>({state:'offline',data:previous.data}))
      }
    }
    void check()
    const interval=window.setInterval(check,5000)
    return ()=>{controller.abort();clearInterval(interval);clearTimeout(expiry)}
  },[])
  return report
}

const clock=new Intl.DateTimeFormat('en-GB',{day:'numeric',month:'short',hour:'2-digit',minute:'2-digit',second:'2-digit'})
function Time({at}:{at:string}){
  return <time dateTime={at} title={at}>{clock.format(new Date(at))}</time>
}

export function Coordinator(){
  const {state,data}=useCoordinator()
  const current=state==='running' && data
  const last=data?.last
  return <details className="coordinator" data-state={state}>
    <summary>
      <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor"
        strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
        <path d="M3 7h17l-4-4M21 17H4l4 4"/>
      </svg>
      Coordinator {state}
      {current && <span role="status">{current.ready.length} ready · {current.waiting.length} waiting</span>}
    </summary>
    <div className="pulse-info">
      {data && <p>Last board scan <Time at={data.checkedAt}/></p>}
      {current ? <>
        <p>Ready for assignment <b>{current.ready.join(', ') || 'None'}</b></p>
        {current.waiting.length>0 && <div><b>Waiting for assignment</b>
          {current.waiting.map(({card,reason})=><p key={card}><b>{card}</b> — {reason}</p>)}
        </div>}
      </> : state!=='checking' && <p>Assignment status unavailable. Retrying automatically.</p>}
      {last ? <p>Last assignment <b>{last.card} → {last.agent}</b> <Time at={last.at}/></p> :
        current && <p>No assignment recorded.</p>}
    </div>
  </details>
}
