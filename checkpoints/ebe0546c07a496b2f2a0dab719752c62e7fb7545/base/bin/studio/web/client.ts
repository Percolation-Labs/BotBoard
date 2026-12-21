import { useEffect, useState, useRef } from 'react'
import { snapshotSchema, commandSchema, type CardInput, type Snapshot } from '../schema.ts'
import type { Send } from './view.ts'

const base = '/v1/views/local/'
type Apply = (snapshot: Snapshot, reset?: boolean) => void

async function response(res: Response) {
  const raw: unknown = await res.json()
  if (!res.ok) {
    if (typeof raw === 'object' && raw && 'error' in raw && typeof raw.error === 'string')
      throw new Error(raw.error)
    throw new Error('Command rejected')
  }
  return snapshotSchema.parse(raw)
}

function connect(apply: Apply, status: (ready:boolean) => void) {
  const stream = new EventSource(base + 'events')
  let generation = 0
  let last = -1
  let timer: number
  const sync = async () => {
    const id = ++generation
    status(false)
    try {
      const snapshot = await response(await fetch(base, {cache:'no-store'}))
      if (id !== generation) return
      last = snapshot.revision
      apply(snapshot, true)
      status(stream.readyState === EventSource.OPEN)
    } catch {
      if (id === generation) timer = window.setTimeout(sync, 1600)
    }
  }
  stream.onopen = sync
  stream.onerror = () => { generation++; status(false) }
  stream.onmessage = event => {
    try {
      const snapshot = snapshotSchema.parse(JSON.parse(event.data))
      if (last >= 0 && snapshot.revision > last + 1) return void sync()
      if (snapshot.revision < last) return
      generation++
      last = snapshot.revision
      apply(snapshot, true)
      status(true)
    } catch { void sync() }
  }
  return () => { generation++; clearTimeout(timer); stream.close() }
}

async function post(action:string,command:unknown) {
  const body=commandSchema.parse(command)
  const res=await fetch(base+action,{
    method:'POST', body:JSON.stringify(body),
    headers:{'X-Studio':'1','Content-Type':'application/json'},
    signal:AbortSignal.timeout(60000)
  })
  return response(res)
}

export function useSession() {
  const [view, setView] = useState<Snapshot>()
  const [online, setOnline] = useState(false)
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const lock = useRef(false)
  const apply: Apply = (next, reset) => setView(current =>
    reset || !current || next.revision > current.revision ? next : current)
  useEffect(() => connect(apply, setOnline), [])
  const send: Send = async (action, target, query, comparisonBase) => {
    if (!online || !view || lock.current) return
    lock.current = true
    setBusy(true)
    setError('')
    try {
      apply(await post(action,{revision:view.revision,requestId:crypto.randomUUID(),target,query,base:comparisonBase}))
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Check current view before retrying')
      try { apply(await response(await fetch(base,{cache:'no-store'}))) }
      catch { setOnline(false) }
    } finally {
      lock.current = false
      setBusy(false)
    }
  }
  const createCard = async (card:CardInput,revision:number,requestId:string) => {
    if (!online || lock.current) throw new Error('Wait for Studio to reconnect.')
    setError('')
    apply(await post('create_card',{card,revision,requestId}))
  }
  return {view, send, online, busy, error, createCard}
}
