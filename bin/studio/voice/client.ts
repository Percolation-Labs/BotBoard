import { readFile } from "node:fs/promises";
import {
  itemSchema, snapshotSchema, commandSchema,
  type Action, type Command,
} from "../schema.ts";

const base = "http://127.0.0.1:7340/v1/views/local/";
const readToken = async () =>
  (await readFile(new URL("../.studio-token", import.meta.url), "utf8")).trim();

export class StudioError extends Error {}

/** Injected ports keep offline verification independent of a running Studio. */
export class Studio {
  private readonly transport: typeof fetch;
  private readonly token: () => Promise<string>;

  constructor(transport = fetch, token = readToken) {
    this.transport = transport;
    this.token = token;
  }

  async #request(path: string, body?: Command) {
    const token = await this.token();
    if (!token) throw new StudioError("Start Studio before connecting.");
    const response = await this.transport(base + path, {
      method: body ? "POST" : "GET",
      headers: { Authorization: "Bearer " + token, "Content-Type": "application/json" },
      body: body ? JSON.stringify(body) : undefined,
      signal: AbortSignal.timeout(60_000),
      redirect: "error",
    });
    if (path === "create_card" && !response.ok) await rejectCard(response);
    if (response.status === 409) {
      throw new StudioError("Conflict. Read get_view and clarify. Never retarget a run.");
    }
    if (!response.ok) {
      throw new StudioError(`Studio HTTP ${response.status}. Check the session and selection before retrying.`);
    }
    const value: unknown = await response.json();
    return value;
  }

  async getView() {
    return snapshotSchema.parse(await this.#request(""));
  }

  async find(query: string) {
    const results = await this.#request("search?" + new URLSearchParams({ q: query }));
    return itemSchema.array().parse(results);
  }

  async send(action: Action, input: unknown) {
    const body = commandSchema.parse(input);
    if (action !== "create_card") return snapshotSchema.parse(await this.#request(action, body));
    if (!body.card) throw new StudioError("Missing card details.");
    const expected = "card/" + body.card.id;
    try {
      const view = snapshotSchema.parse(await this.#request(action, body));
      if (view.selected === expected && view.items.some(item => item.id === expected)) return view;
    } catch (error) {
      if (error instanceof StudioError) throw error;
    }
    throw new StudioError(
      `Card creation unconfirmed. Check Cards for ${expected} before retrying with the same requestId ${body.requestId}.`
    );
  }
}

async function rejectCard(response: Response) {
  if (response.status === 403) throw new StudioError("Authorization failed. Check the Studio session.");
  if (![400, 409].includes(response.status)) throw new Error("Unconfirmed");
  const data: unknown = await response.json().catch(() => null);
  const reason = data && typeof data === "object" && "error" in data ? data.error : null;
  if (reason === "Card ID already exists.") throw new StudioError("Card ID already exists. Inspect Cards before choosing another ID.");
  if (reason === "Close the reader first.") throw new StudioError("Close the reader first.");
  if (response.status === 409) throw new StudioError("Conflict. Inspect Cards and reread get_view before retrying.");
  throw new StudioError("Invalid card. Review the ID, title, acceptance and distinct modules.");
}
