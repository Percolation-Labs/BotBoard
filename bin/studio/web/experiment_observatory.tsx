import {z} from 'zod'

const widthRow=z.object({width:z.int(),batches:z.int(),commits_evaluated:z.int(),
  file_disjoint_fraction:z.number(),surface_disjoint_fraction:z.number(),optimistic_edge_safe_fraction:z.number()})
const seamRow=z.object({left:z.string(),right:z.string(),left_group:z.string(),right_group:z.string(),
  cochanges:z.int(),group_imports_each_other:z.boolean()})

export const observatoryFields={
  structure:z.object({files_measured:z.int(),total_loc:z.int(),total_bytes:z.int(),
    median_file_loc:z.int(),p90_file_loc:z.int(),max_file_loc:z.int(),
    cap_300_compliant:z.int(),cap_300_compliance_fraction:z.number(),oversized_file_count:z.int(),
    static_import_edges:z.int(),module_cycle_count:z.int(),touch_gini:z.number(),
    module_cycles:z.array(z.array(z.string())),
    oversized_files:z.array(z.object({path:z.string(),loc:z.int()})),
    top_fan_in_files:z.array(z.object({path:z.string(),importers:z.int()})),
    top_contention_files:z.array(z.object({path:z.string(),commits:z.int(),commit_fraction:z.number()}))}).optional(),
  promise_seams:z.object({cross_boundary_strong_pairs:z.int(),prod_cross_boundary_pairs:z.int(),
    test_coupled_cross_pairs:z.int(),prod_with_direct_import:z.int(),
    unimported_candidate_seams:z.int(),unimported_without_group_import:z.int(),
    unimported_fraction:z.number(),top_seams:z.array(seamRow)}).optional(),
  latent_surfaces:z.object({edges_used:z.int(),clustered_files:z.int(),latent_cluster_count:z.int(),
    boundary_alignment_purity:z.number(),declared_modularity:z.number(),latent_modularity:z.number(),
    modularity_gap:z.number(),misaligned_cluster_count:z.int()}).optional(),
  aging:z.object({epoch_count:z.int(),h1_median_lines_vs_log_loc_slope:z.number(),
    h1_mean_groups_vs_log_loc_slope:z.number(),h2_overall_p90_context_byte_share:z.number()}).optional(),
  interfaces:z.object({interface_files:z.int(),interface_repo_share:z.number(),interface_touch_share:z.number(),
    interface_churn_ratio:z.number(),interface_commits:z.int(),impl_only_commits:z.int(),
    interface_commit_mean_files:z.number(),impl_commit_mean_files:z.number(),
    interface_fanout_multiplier:z.number(),interface_cross_boundary_rate:z.number(),
    impl_cross_boundary_rate:z.number()}).optional(),
  concurrency:z.object({median_files_per_commit:z.number(),p90_files_per_commit:z.number(),
    widths:z.array(widthRow),prod_only_widths:z.array(widthRow),
    top_collision_files_w5:z.array(z.object({path:z.string(),collisions_at_w5:z.int()})),
    top_collision_surfaces_w5:z.array(z.object({surface:z.string(),collisions_at_w5:z.int()})),
    prod_top_collision_files_w5:z.array(z.object({path:z.string(),collisions_at_w5:z.int()})),
    prod_top_collision_surfaces_w5:z.array(z.object({surface:z.string(),collisions_at_w5:z.int()}))}).optional(),
  antifragility:z.object({repair_commits_observed:z.int(),matched_exposure_windows:z.int(),
    median_exposure_commits:z.number(),median_exposure_hours:z.number(),
    early_half_leak_rate:z.number(),late_half_leak_rate:z.number(),leak_rate_delta:z.number(),
    early_half_median_exposure_hours:z.number(),late_half_median_exposure_hours:z.number(),
    exposure_hours_delta:z.number()}).optional(),
  hunk_rework:z.object({window_commits:z.int(),horizon_commits:z.int(),hunks_evaluated:z.int(),
    hunks_reworked:z.int(),overall_rework_rate:z.number(),
    local_commit_hunks:z.int(),local_commit_rework_rate:z.number(),
    cross_boundary_commit_hunks:z.int(),cross_boundary_rework_rate:z.number(),
    capped_file_hunks:z.int(),capped_file_rework_rate:z.number(),
    oversized_file_hunks:z.int(),oversized_file_rework_rate:z.number(),
    median_survival_commits:z.number(),median_survival_hours:z.number()}).optional(),
  test_taxonomy:z.object({test_files_scanned:z.int(),test_cases_scanned:z.int(),
    redundant_candidate_cases:z.int(),redundant_candidate_fraction:z.number(),
    classes:z.object({wiring_mock:z.int(),shape_only:z.int(),echo_trivial:z.int(),
      assertionless:z.int(),snapshot:z.int(),volatile_skipped:z.int(),behavioral:z.int()}),
    missing_guard_coverage:z.object({error_path_cases:z.int(),error_path_fraction:z.number(),
      relation_property_cases:z.int(),relation_property_fraction:z.number(),
      concurrency_lifecycle_cases:z.int(),concurrency_lifecycle_fraction:z.number()})}).optional(),
  recommendations:z.array(z.object({kind:z.string(),priority:z.string(),target:z.string(),
    evidence:z.string(),recommendation:z.string()})).optional(),
}

const obsSchema=z.object(observatoryFields)
type Obs=z.infer<typeof obsSchema>
const pct=(n:number)=>`${Math.round(n*100)}%`
const dec=(n:number,d=2)=>n.toFixed(d)

export function ObservatoryPanels({data}:{data:Obs}){
  if(!data.structure||!data.concurrency||!data.hunk_rework||!data.promise_seams||!data.latent_surfaces||!data.interfaces||!data.aging||!data.antifragility){
    return <p className="experiment-intro">Refresh this snapshot to compute the full Surface Engineering Observatory metrics (H1–H9).</p>
  }
  const s=data.structure, p=data.promise_seams, l=data.latent_surfaces
  const i=data.interfaces, c=data.concurrency, r=data.hunk_rework, a=data.aging, af=data.antifragility
  return <>
    <h3>Seeing surfaces · H7 &amp; H8 structural gauges</h3>
    <p className="experiment-intro">Compares declared boundaries against latent co-change communities and static imports across {s.files_measured.toLocaleString()} source files ({s.total_loc.toLocaleString()} LOC).</p>
    <div className="experiment-stats">
      <div><b>{pct(s.cap_300_compliance_fraction)}</b><span>files ≤ 300 LOC ({s.oversized_file_count} over · p90 {s.p90_file_loc})</span></div>
      <div><b>{pct(l.boundary_alignment_purity)}</b><span>latent cluster alignment purity ({l.latent_cluster_count} clusters)</span></div>
      <div><b>{dec(l.modularity_gap,3)}</b><span>modularity gap (latent {dec(l.latent_modularity,2)} vs declared {dec(l.declared_modularity,2)})</span></div>
      <div><b>{p.unimported_candidate_seams}</b><span>unimported prod promise seams ({pct(p.unimported_fraction)} of prod cross pairs)</span></div>
    </div>
    <div className="experiment-columns">
      <div><h3>Structural concentration</h3>
        <p>Commit touch Gini {dec(s.touch_gini,2)} · {s.static_import_edges.toLocaleString()} static import edges · {s.module_cycle_count} module import cycle{s.module_cycle_count===1?'':'s'}.</p>
        <p>Interface churn ratio {dec(i.interface_churn_ratio,2)}× ({i.interface_files} interface files) · interface edits fan out {dec(i.interface_fanout_multiplier,2)}× ({dec(i.interface_commit_mean_files,1)} vs {dec(i.impl_commit_mean_files,1)} files/commit).</p>
      </div>
      <div><h3>Aging &amp; context budget · H1 &amp; H2</h3>
        <p>Change-cost slope vs log(LOC): {dec(a.h1_median_lines_vs_log_loc_slope,2)} lines · {dec(a.h1_mean_groups_vs_log_loc_slope,2)} surfaces across {a.epoch_count} epochs.</p>
        <p>p90 commit context share: {pct(a.h2_overall_p90_context_byte_share)} of total source bytes.</p>
      </div>
    </div>
    {p.top_seams.length>0&&<>
      <h3>Candidate hidden promises (unimported cross-boundary seams)</h3>
      <div className="hotspot-list">{p.top_seams.slice(0,8).map(seam=><div key={seam.left+'|'+seam.right}>
        <div><code>{seam.left}</code><span aria-hidden="true">↔</span><code>{seam.right}</code></div>
        <b>{seam.cochanges}×</b><small>{seam.left_group} ↔ {seam.right_group} · {seam.group_imports_each_other?'group imports exist, no direct file import':'no group or file import edge'}</small>
      </div>)}</div>
    </>}
    <h3>Optimistic-trunk concurrency · H4 replay</h3>
    <p className="experiment-intro">Sliding parallel batches of W commits (median {dec(c.median_files_per_commit,1)} files/commit, p90 {dec(c.p90_files_per_commit,1)}). Optimistic edge-safe means disjoint files and no interface edit.</p>
    <div className="comparison-scroll"><table className="comparison-table">
      <thead><tr><th>Parallel agents (W)</th><th>File-disjoint (all)</th><th>Surface-disjoint (all)</th><th>Edge-safe (all)</th><th>File-disjoint (prod)</th><th>Surface-disjoint (prod)</th></tr></thead>
      <tbody>{c.widths.map((row,idx)=>{const pr=c.prod_only_widths[idx];return <tr key={row.width}>
        <th>W = {row.width}<small>{row.batches} batches</small></th>
        <td>{pct(row.file_disjoint_fraction)}</td><td>{pct(row.surface_disjoint_fraction)}</td><td>{pct(row.optimistic_edge_safe_fraction)}</td>
        <td>{pr?pct(pr.file_disjoint_fraction):'—'}</td><td>{pr?pct(pr.surface_disjoint_fraction):'—'}</td>
      </tr>})}</tbody>
    </table></div>
    {c.prod_top_collision_files_w5.length>0&&<div className="experiment-columns">
      <div><h3>Top prod collision files (W=5)</h3><ul>{c.prod_top_collision_files_w5.slice(0,5).map(f=><li key={f.path}><code>{f.path}</code> · {f.collisions_at_w5} collisions</li>)}</ul></div>
      <div><h3>Top prod collision surfaces (W=5)</h3><ul>{c.prod_top_collision_surfaces_w5.slice(0,5).map(x=><li key={x.surface}><code>{x.surface}</code> · {x.collisions_at_w5} collisions</li>)}</ul></div>
    </div>}
    <h3>Real hunk rework &amp; antifragility · H6 &amp; H9</h3>
    <div className="experiment-stats">
      <div><b>{pct(r.overall_rework_rate)}</b><span>hunks reworked within {r.horizon_commits} commits ({r.hunks_reworked}/{r.hunks_evaluated})</span></div>
      <div><b>{pct(r.local_commit_rework_rate)} vs {pct(r.cross_boundary_rework_rate)}</b><span>local vs cross-boundary hunk rework</span></div>
      <div><b>{pct(r.capped_file_rework_rate)} vs {pct(r.oversized_file_rework_rate)}</b><span>≤300 LOC vs &gt;300 LOC file rework</span></div>
      <div><b>{dec(af.median_exposure_hours,1)}h</b><span>median repair exposure ({dec(af.median_exposure_commits,1)} commits · leak Δ {dec(af.leak_rate_delta*100,1)}pp)</span></div>
    </div>
    {data.test_taxonomy&&data.test_taxonomy.test_cases_scanned>0&&<>
      <h3>Test taxonomy &amp; pruning · H10 static rubric</h3>
      <div className="experiment-stats">
        <div><b>{pct(data.test_taxonomy.redundant_candidate_fraction)}</b><span>static redundant candidates ({data.test_taxonomy.redundant_candidate_cases}/{data.test_taxonomy.test_cases_scanned} cases)</span></div>
        <div><b>{data.test_taxonomy.classes.wiring_mock}</b><span>mock/wiring · {data.test_taxonomy.classes.shape_only} shape · {data.test_taxonomy.classes.echo_trivial} echo · {data.test_taxonomy.classes.assertionless} assertionless</span></div>
        <div><b>{pct(data.test_taxonomy.missing_guard_coverage.error_path_fraction)}</b><span>error-path coverage ({data.test_taxonomy.missing_guard_coverage.error_path_cases} cases)</span></div>
        <div><b>{pct(data.test_taxonomy.missing_guard_coverage.relation_property_fraction)} / {pct(data.test_taxonomy.missing_guard_coverage.concurrency_lifecycle_fraction)}</b><span>relation/property vs concurrency/lifecycle cases</span></div>
      </div>
    </>}
    {data.recommendations&&data.recommendations.length>0&&<>
      <h3>Surface engineering action plan (deterministic)</h3>
      <div className="hotspot-list">{data.recommendations.map((rec,idx)=><div key={rec.kind+idx}>
        <div><code>{rec.target}</code><span aria-hidden="true">→</span><code>{rec.kind}</code></div>
        <b>{rec.priority}</b><small>{rec.evidence} · {rec.recommendation}</small>
      </div>)}</div>
    </>}
  </>
}
