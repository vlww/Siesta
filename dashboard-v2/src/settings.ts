import { useSyncExternalStore } from "react";
import { C } from "./tokens";

/** Console settings, kept in localStorage. "hot" swaps the live forecast for the hot-day profile (104°). */
export type Settings = { heat: "live" | "hot"; place: string; theme: "dark" | "light" };
export const PLACES: Record<string, { label: string; lat: number; lon: number }> = {
  austin: { label: "Austin", lat: 30.2849, lon: -97.7341 },
  houston: { label: "Houston", lat: 29.7604, lon: -95.3698 },
  phoenix: { label: "Phoenix", lat: 33.4484, lon: -112.074 },
  miami: { label: "Miami", lat: 25.7617, lon: -80.1918 },
};
const KEY = "siesta:settings";
const DEFAULTS: Settings = { heat: "live", place: "austin", theme: "dark" };

let cur: Settings = (() => {
  try { return { ...DEFAULTS, ...JSON.parse(localStorage.getItem(KEY) ?? "{}") }; } catch { return DEFAULTS; }
})();
const subs = new Set<() => void>();

const DARK = { ...C };
const LIGHT = { ...C, bg: "#f7f0e9", surface: "#fffaf5", ground: "#efe2d6", rule: "#e2d3c7", bone: "#2a0806", muted: "#7a665c",
  amber: "#b7761a", shade: "#3f7f83" };

/** Charts read colors from C, so the theme rewrites C in place and the app remounts (App is keyed by theme). */
function applyTheme(t: Settings["theme"]) {
  Object.assign(C as Record<string, string>, t === "light" ? LIGHT : DARK);
  document.documentElement.dataset.theme = t;
}
applyTheme(cur.theme);

export function setSettings(p: Partial<Settings>) {
  cur = { ...cur, ...p };
  localStorage.setItem(KEY, JSON.stringify(cur));
  if (p.theme) applyTheme(cur.theme);
  subs.forEach((f) => f());
}

export function useSettings(): Settings {
  return useSyncExternalStore((f) => { subs.add(f); return () => subs.delete(f); }, () => cur);
}

/** Query string for the heat endpoints. */
export function heatQuery(s: Settings) {
  const p = PLACES[s.place] ?? PLACES.austin;
  return `?lat=${p.lat}&lon=${p.lon}${s.heat === "hot" ? "&scenario=hot" : ""}`;
}
