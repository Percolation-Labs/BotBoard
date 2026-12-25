import { z } from "zod";

const text = z.string();
export const itemSchema = z.strictObject({
  id: text.min(1), kind: z.enum(["node","edge","claim"]), name: text,
  summary: text, from: text, to: text, parent: text, checks: z.array(text),
  risks: z.array(text).default([]),
  edgeKind: z.enum(["","sync","async","ui","aspect","data"]).default(""),
  status: z.enum(["unknown","running","passed","failed","unrecorded"]), detail: text,
  module: text.optional(), files: z.array(text).optional(), interfaces: z.array(text).optional(),
});
export const readerSchema = z.strictObject({
  kind: z.enum(["files","source","diff","historical"]),
  sha: text, base: text, path: text, content: text,
  files: z.array(text), changed: z.array(text), items: z.array(itemSchema),
});
export type Reader = z.infer<typeof readerSchema>;
export const checkInfoSchema = z.strictObject({
  name: text.min(1),
  clock: z.enum(["push","trunk","full"]),
  auto: z.boolean(),
  kind: text,
  summary: text,
  status: z.enum(["unknown","running","passed","failed","unrecorded"]),
  detail: text,
  durationMs: z.int().nonnegative().optional(),
});
export const arrangementSchema = z.enum(["grid","tiers","flow","verticals","aspects","weight"]);
export const snapshotSchema = z.strictObject({
  revision: z.int().nonnegative(), commit: text, items: z.array(itemSchema),
  checks: z.array(checkInfoSchema).default([]),
  project: text.default("p001"), scope: text.default(""),
  modules: z.array(z.object({id:text,name:text})).default([]), mapWarning:text.default(""),
  reader: readerSchema.optional(),
  selected: text, mode: text, query: text, results: z.array(text),
  message: text, pending: text, layout: z.enum(["map","list","detail"]),
  arrangement: arrangementSchema.default("grid"),
});
export const cardSchema = z.strictObject({
  id: text.trim().regex(/^[a-z][a-z0-9-]{0,31}$/),
  title: text.trim().min(1).max(160),
  acceptance: text.trim().min(1).max(2048),
  modules: z.array(text.trim().regex(/^[a-z][a-z0-9-]{0,31}$/)).min(1).max(64)
    .refine(xs => new Set(xs).size === xs.length, "Choose each module once"),
});
export type CardInput = z.infer<typeof cardSchema>;
export const commandSchema = z.strictObject({
  revision: z.int().nonnegative(), requestId: text.min(1).max(128),
  card: cardSchema.optional(),
  base: text.regex(/^[0-9a-f]{40}$/).optional(),
  target: text.max(256).optional(), query: text.max(1024).optional(),
  layout: z.enum(["map","list","detail"]).optional(),
  runId: text.min(1).max(128).optional(),
  state: z.enum(["pending","ready","failed"]).optional(),
  title: text.max(160).optional(), summary: text.max(512).optional(),
  detail: text.max(12000).optional(), context: text.max(256).optional(),
});
export const actionSchema = z.enum([
  "show","context","expand","explain","run_here","suggestions","suggest","search","back",
  "arrange","create_card","enable_recording",
  "files","source","diff","historical","close_reader",
  "draft_node","draft_edge","draft_note","draft_risk","draft_check","discard_draft","review_followup",
]);
export type CheckInfo = z.infer<typeof checkInfoSchema>;
export type Item = z.infer<typeof itemSchema>;
export type Snapshot = z.infer<typeof snapshotSchema>;
export type Command = z.infer<typeof commandSchema>;
export type Action = z.infer<typeof actionSchema>;
