#!/usr/bin/env node
/**
 * Reproduces upstream issue #312 / PR #313 against a *real* socket.
 *
 * The failure: a relay that ACCEPTS the TCP connection and then never
 * completes the WebSocket upgrade fires neither `open` nor `error`, so
 * `RelayClient.connect()` never settles. Because hosts run extension commands
 * one at a time, that single unsettled promise silences every later command —
 * including `/remote-pi stop` — for the life of the process, and the agent
 * stays half-up with no relay socket. Only restarting Pi recovers it.
 *
 * This script needs no relay: a plain TCP listener that accepts and stays
 * silent is enough (a hung relay process, a black-holing firewall, or an LB
 * with a dead upstream all look identical from the client).
 *
 * Usage:
 *   node scripts/repro-313-handshake-stall.mjs [--client <path-to-dist-relay_client.js>]
 *
 * Exit code 0 means the client behaved (settled within the deadline);
 * exit code 1 means it hung — i.e. the bug is present.
 */
import { createServer } from "node:net";
import { pathToFileURL } from "node:url";
import { resolve } from "node:path";

const argIdx = process.argv.indexOf("--client");
const clientPath = resolve(
  argIdx > 0 ? process.argv[argIdx + 1] : "dist/transport/relay_client.js",
);
const OUTER_DEADLINE_MS = 15_000; // longer than the PR's 10s handshake budget

const server = createServer((socket) => {
  // Accept, then say nothing. No HTTP 101, no error, no close.
  socket.on("error", () => {});
});
await new Promise((r) => server.listen(0, "127.0.0.1", r));
const { port } = server.address();
const url = `ws://127.0.0.1:${port}/pi`;

const { RelayClient } = await import(pathToFileURL(clientPath).href);
const { generateEd25519Keypair } = await import(
  pathToFileURL(resolve("dist/pairing/crypto.js")).href
);

const client = new RelayClient(url, generateEd25519Keypair());
const started = Date.now();

let outcome = "PENDING (connect() never settled)";
try {
  const result = await Promise.race([
    client.connect().then(
      () => "RESOLVED (unexpected — the silent peer should never complete)",
      (err) => `REJECTED after ${Date.now() - started}ms: ${err?.message ?? err}`,
    ),
    new Promise((r) => setTimeout(() => r(outcome), OUTER_DEADLINE_MS)),
  ]);
  outcome = result;
} finally {
  try {
    client.close();
  } catch {
    // best effort
  }
  server.close();
}

console.log(`client: ${clientPath}`);
console.log(`outcome: ${outcome}`);
process.exit(outcome.startsWith("PENDING") ? 1 : 0);
