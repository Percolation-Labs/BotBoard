import {useState,useMemo,useRef,useEffect, type ReactNode} from 'react'
import hljs from 'highlight.js/lib/core'
import typescript from 'highlight.js/lib/languages/typescript'
import ocaml from 'highlight.js/lib/languages/ocaml'
import bash from 'highlight.js/lib/languages/bash'
import json from 'highlight.js/lib/languages/json'
import css from 'highlight.js/lib/languages/css'
import diff from 'highlight.js/lib/languages/diff'
import markdown from 'highlight.js/lib/languages/markdown'
import xml from 'highlight.js/lib/languages/xml'
import type {Reader,Item} from '../schema.ts'
import {testFile,selected,splitDetail,work,type Screen} from './view.ts'
import {CommitMeta} from './controls.tsx'
import {CopySpec} from './inspector.tsx'
import {Graph} from './map.tsx'

for (const [name,grammar] of Object.entries({typescript,ocaml,bash,json,css,diff,markdown,xml}))
  hljs.registerLanguage(name,grammar)

const languages:Record<string,string>={
  ts:'typescript',tsx:'typescript',js:'typescript',mjs:'typescript',
  ml:'ocaml',mli:'ocaml',sh:'bash',css:'css',json:'json',html:'xml',svg:'xml',md:'markdown'
}

function spans(node:Node):ReactNode {
  return Array.from(node.childNodes,(child,key)=>{
    if (child.nodeType===Node.TEXT_NODE) return child.textContent
    if (child instanceof Element && child.tagName==='SPAN')
      return <span key={key} className={child.className}>{spans(child)}</span>
    return child.textContent
  })
}

function highlight(content:string,language:string){
  if (!language || !hljs.getLanguage(language)) return content
  const template=document.createElement('template')
  template.innerHTML=hljs.highlight(content,{language,ignoreIllegals:true}).value
  return spans(template.content)
}

function Code({file}:{file:Reader}){
  const {content,path,kind}=file
  const ext=path.split('.').pop() || ''
  const language=kind==='diff'?'diff':languages[ext]
  const tokens=useMemo(()=>highlight(content,language),[content,language])
  const lines=content.split('\n')
  if (!content) return <p className="empty">{kind==='diff'?'No differences.':'Empty file.'}</p>
  return <pre tabIndex={0} aria-label="Source text">
    <span aria-hidden="true" className="gutter">{lines.map((_,i)=>i+1).join('\n')}</span>
    <code className="hljs">{tokens}</code>
  </pre>
}

function Directory({file,send}:Screen & {file:Reader}){
  const [query,setQuery]=useState('')
  const [filter,setFilter]=useState('All')
  const paths=file.files.filter(p=>p.toLowerCase().includes(query.toLowerCase()) &&
    (filter==='All'||(filter==='Tests'?testFile(p):file.changed.includes(p))))
  return <>
    <div className="filters">
      <input type="search" aria-label="Filter files" placeholder="Filter files…" value={query}
        onChange={e=>setQuery(e.target.value)}/>
      {['All','Changed','Tests'].map(f=><button key={f} aria-pressed={f===filter}
        onClick={()=>setFilter(f)}>{f}</button>)}
    </div>
    <div className="directory">
      {!paths.length && <p className="empty">No matching files at this revision.</p>}
      {paths.map(path=><button key={path} className="file" data-path={path}
        title={path} onClick={()=>send('source',file.sha,path,file.base||undefined)}>
        <span>{path}</span>
        {file.changed.includes(path) && <small>Changed</small>}
        <span aria-hidden>›</span>
      </button>)}
    </div>
  </>
}

function Toolbar({file,send}:Screen & {file:Reader}){
  const {sha,kind,path,base}=file
  return <>
    <div className="tools">
      <button aria-pressed={kind==='files'} onClick={()=>send('files',sha,undefined,base||undefined)}>Files</button>
      {path && file.files.includes(path) &&
        <button aria-pressed={kind==='source'} onClick={()=>send('source',sha,path,base||undefined)}>Source</button>}
      <button aria-pressed={kind==='diff'} onClick={()=>send('diff',sha,path||undefined,base||undefined)}>Diff</button>
      <button aria-pressed={kind==='historical'} onClick={()=>send('historical',sha,undefined,base||undefined)}>Historical map</button>
      <button aria-label="Close reader" title="Close reader" onClick={()=>send('close_reader')}>×</button>
    </div>
    <div className="revision">
      <code title={sha}>{base && kind==='diff' ? base.slice(0,8)+' → ':''}{sha.slice(0,8)}</code>
      {path || ({files:'Committed files',source:'Source',diff:'All changes',historical:'Historical schematic · Read only'})[kind]}
    </div>
  </>
}

export function SourceReader(screen:Screen & {controls:boolean}){
  const {view}=screen
  const file=view.reader
  const item=selected(view)
  if (item && /^(commit|spec|decision)\//.test(item.id) && (!file || file.sha===item.id.split('/')[1]))
    return <Review key={item.id} {...screen} item={item}/>
  if (!file) return null
  const graph={...view,items:file.items,commit:file.sha,selected:''}
  return <section className="reader" data-kind={file.kind} key={file.sha+file.path+file.kind}>
    <Toolbar {...screen} file={file}/>
    {file.kind==='files'? <Directory {...screen} file={file}/> :
      file.kind==='historical'? <div className="history-map" inert>
        <Graph view={graph} send={()=>{}} controls={false}/>
      </div> : <Code file={file}/>}
  </section>
}

type ReviewProps = Screen & {item:Item,controls:boolean}

function Review({view,send,item,controls}:ReviewProps){
  const sha=item.id.split('/')[1]
  const commit=view.items.find(i=>i.id==='commit/'+sha)
  const group=work(item)!
  const file=view.reader
  const base=file?.base || undefined
  const {text,lines}=splitDetail(commit?.detail??'','Changed files')
  const changed=file?.changed ?? lines
  const [browse,setBrowse]=useState(false)
  const full=file && (file.kind==='files'||browse||!!file.path&&!changed.includes(file.path))
  const linked=view.items.find(i=>i.id===item.parent)
  const title=full?'Repository':'Changed files'
  return <section className="review">
    <div className="reviewhead">
      <div>
        <button className="review-back" onClick={()=>send('search',undefined,group.query)}>
          <svg aria-hidden="true" viewBox="0 0 24 24" width="19" height="19" fill="none"
            stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
            <path d="M20 12H4m7-7-7 7 7 7"/>
          </svg>Back to {group.name}
        </button>
        <h2>{item.name}</h2>
        {commit?<CommitMeta item={commit}/>:<small>Source commit unavailable</small>}
      </div>
      <div className="review-links">
        {linked && <button className="choice" data-id={linked.id}
          onClick={()=>send('show',linked.id)}>Card · {linked.name}</button>}
        {commit && <button onClick={()=>send('historical',sha,undefined,base)}>Historical map</button>}
        {commit && (full?<button onClick={()=>{setBrowse(false);send('close_reader')}}>Changed files</button>:
          <button onClick={()=>send('files',sha,undefined,base)}>Browse repository</button>)}
      </div>
    </div>
    <div className={"reviewpanes"+(!file?" article-view":"")}>
      <Paths key={title} title={title} paths={full?file.files:changed} current={file?.path??''}
        open={path=>{setBrowse(!!full);send(full?'source':'diff',sha,path,base)}}/>
      <Preview item={item} view={view} send={send} controls={controls} commit={commit} text={text}/>
    </div>
  </section>
}

function Paths({title,paths,current,open}:{
  title:string,paths:string[],current:string,open:(path:string)=>void
}){
  const [query,setQuery]=useState('')
  const [tests,filter]=useState(false)
  const root=useRef<HTMLDivElement>(null)
  const list=paths.filter(path=>(!tests || testFile(path)) && path.toLowerCase().includes(query.toLowerCase()))
  useEffect(()=>{
    const active=root.current?.querySelector('button[aria-pressed=true]')
    active?.scrollIntoView({block:'nearest'})
  },[current])
  return <aside className="paths">
    <div className="scope-heading"><h3>{title} · {paths.length}</h3>
      <button aria-pressed={tests} onClick={()=>filter(!tests)}>Tests</button></div>
    <input type="search" aria-label="Filter files" placeholder="Filter files…" value={query}
      onChange={e=>setQuery(e.target.value)}/>
    <div className="directory" ref={root}>
      {list.map(path=><button key={path} className="file" data-path={path}
        title={path} aria-pressed={current===path} onClick={()=>open(path)}><span>{path}</span></button>)}
      {!list.length && <p className="empty">{paths.length?'No matching files.':'No files in this view.'}</p>}
    </div>
  </aside>
}

type PreviewProps=ReviewProps & {text:string,commit?:Item}

function Preview(props:PreviewProps){
  const {view,send}=props
  const file=view.reader
  const map=file?.kind==='historical'
  const path=file?.path
  const graph=file && {...view,items:file.items,commit:file.sha,selected:''}
  const preview=useRef<HTMLElement>(null)
  useEffect(()=>{if(file) preview.current?.scrollIntoView({block:'nearest'})},[file?.path,file?.kind])
  return <section ref={preview} className="reader" data-kind={file?.kind??'summary'}>
    {file && <div className="preview-tools">
      <strong>{path || (map?'Historical schematic · Read only':file.kind==='diff'?'All changes':'Repository')}</strong>
      {path && <>
        <button aria-pressed={file.kind==='diff'}
          onClick={()=>send('diff',file.sha,path,file.base||undefined)}>Diff</button>
        {file.files.includes(path) && <button aria-pressed={file.kind==='source'}
          title={path} onClick={()=>send('source',file.sha,path,file.base||undefined)}>Source</button>}
      </>}
      <button aria-label="Close reader" title="Close reader" onClick={()=>send('close_reader')}>×</button>
    </div>}
    {file?.kind==='diff' && file.base && <code className="comparison">
      {file.base.slice(0,8)} → {file.sha.slice(0,8)}
    </code>}
    {map && graph ? <div className="history-map" inert>
      <Graph view={graph} send={()=>{}} controls={false}/>
    </div> : file && file.kind!=='files'? <Code file={file} key={file.path+file.kind}/> :
      file ? <p className="empty">Select a file to read its source.</p> : <RecordBody {...props}/>}
  </section>
}

function Editorial({text}:{text:string}) {
  const blocks=text.trim().replace(/\n(?=(?:Decision|Context|Consequences|Acceptance|Evidence|Supersedes|Clauses?):)/g,'\n\n').split(/\n\s*\n/)
  return <div className="article-copy">{blocks.filter(Boolean).map((block,index)=>{
    const label=/^(Decision|Context|Consequences|Alternatives|Acceptance(?: observed)?|Evidence|Observed|Supersedes|Clauses?):\s*([\s\S]*)$/i.exec(block)
    const lines=(label?label[2]:block).split('\n')
    const first=lines.findIndex(line=>/^\s*[-*] /.test(line))
    const list=first>=0 && lines.slice(first).every(line=>/^\s*[-*] /.test(line))
    const paragraph=(list?lines.slice(0,first):lines).join(' ')
    return <section key={index}>{label && <h4>{label[1]}</h4>}{paragraph && <p>{paragraph}</p>}
      {list && <ul>{lines.slice(first).map((line,i)=><li key={i}>{line.replace(/^\s*[-*] /,'')}</li>)}</ul>}
    </section>
  })}</div>
}

function RecordBody({item,commit,text,controls,send}:PreviewProps){
  const spec=item.id.startsWith('spec/')
  const history=item.id.startsWith('commit/')
  const origin=commit && !history ? '\n'+commit.name+'\nGit '+commit.id.slice(7) : ''
  const [lead,fields]=origin?item.detail.split(origin):['',text]
  const clean=(fields??'').split('\nOther paths\n')[0].split('\n').filter(line=>!/^(Git |Parents |Agent: |Card: )/.test(line)).join('\n').trim()
  const body=history ? clean : spec ? item.summary+'\n\n'+clean : lead+'\n\n'+clean
  return <article className="review-summary">
    <h3>{history?'Commit journal':spec?'Specification':'Decision record'}</h3>
    {body.trim()?<Editorial text={body}/>:<p>Select a changed file to inspect its diff.</p>}
    {commit && !history && <button className="origin-link" onClick={()=>send('show',commit.id)}>
      View source commit <code>{commit.id.slice(7,15)}</code><span>{commit.name}</span><span aria-hidden="true">↗</span>
    </button>}
    {spec && controls && <CopySpec text={item.detail}/>}
    <details className="record-raw"><summary>Original record</summary>
      <p className="evidence">{history?text:item.detail}</p>
    </details>
  </article>
}
