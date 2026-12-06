/** Where the console's data lives. Served by the Siesta server itself: same origin, plain paths.
 *  Hosted elsewhere (a static build with VITE_API set): every request goes to that server, carrying the
 *  access key in the path. Open the hosted page once as  …/#k=<key>  and the key is remembered. */
const BASE = ((import.meta.env.VITE_API as string | undefined) ?? "").replace(/\/$/, "");
const STORE = "siesta:key";

function readKey(): string {
  const m = location.hash.match(/[#&]k=([^&]+)/);
  if (m) {
    const k = decodeURIComponent(m[1]);
    try { localStorage.setItem(STORE, k); } catch { /* private mode: keep for this visit */ }
    history.replaceState(null, "", location.pathname + location.search);
    return k;
  }
  try { return localStorage.getItem(STORE) ?? ""; } catch { return ""; }
}

const KEY = BASE ? readKey() : "";
export const remote = !!BASE;
export const needsKey = remote && !KEY;

const root = () => (BASE ? `${BASE}/k/${encodeURIComponent(KEY)}` : "");
/** URL for an API path or a /brand file. */
export const api = (path: string) => root() + path;
/** WebSocket URL for a path such as /ws/live. */
export const wsUrl = (path: string) => {
  if (!BASE) return `${location.protocol === "https:" ? "wss" : "ws"}://${location.host}${path}`;
  return root().replace(/^http/, "ws") + path;
};
