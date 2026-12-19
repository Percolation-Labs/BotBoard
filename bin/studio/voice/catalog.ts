import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { InMemoryTransport } from "@modelcontextprotocol/sdk/inMemory.js";
import { Studio } from "./client.ts";
import { createBridge } from "./tools.ts";

async function catalog() {
  const server = createBridge(new Studio());
  const client = new Client({ name: "studio-catalog", version: "1" });
  const [local, remote] = InMemoryTransport.createLinkedPair();
  try {
    await server.connect(remote);
    await client.connect(local);
    const tools = [];
    let cursor: string | undefined;
    do {
      const page = await client.listTools({ cursor });
      tools.push(...page.tools);
      cursor = page.nextCursor;
    } while (cursor);
    process.stdout.write(JSON.stringify(tools) + "\n");
  } finally {
    await client.close();
    await server.close();
  }
}

catalog().catch(() => {
  console.error("Could not export Studio tool definitions.");
  process.exitCode = 1;
});
