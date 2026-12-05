import { scaleLinear } from "d3-scale";
import { C, STRAIN_RAMP, CORE_RAMP, READINESS_RAMP, HEAT_BANDS, HEAT_BASE, WORDS, WORD_LOW } from "./tokens";

export { C };

const ramp = (stops: [number, string][]) =>
  scaleLinear<string>().domain(stops.map((s) => s[0])).range(stops.map((s) => s[1])).clamp(true);

/** The phone's heat ramps (Theme.swift), shared through the generated tokens. */
export const strainColor = ramp(STRAIN_RAMP);
export const coreColor = ramp(CORE_RAMP);
export const readinessColor = ramp(READINESS_RAMP);
/** Readiness as text: never darker than ember so it reads on the dark ground (S.readinessText). */
export const readinessText = (s: number) => (s < 55 ? C.ember : readinessColor(s));
export const heatColor = (hi: number) => HEAT_BANDS.find(([v]) => hi >= v)?.[1] ?? HEAT_BASE;
export const readinessWord = (s: number | null | undefined) =>
  s == null ? "" : WORDS.find(([v]) => s >= v)?.[1] ?? WORD_LOW;

/** NWS heat index bands. */
export const heatZone = (hi: number) =>
  hi >= 125 ? "Extreme danger" : hi >= 103 ? "Danger" : hi >= 90 ? "Extreme caution" : hi >= 80 ? "Caution" : "Lower risk";

/** Card status, one accent each, the same meaning as on the phone and the band's light. */
export type Status = "alert" | "break" | "near" | "ok" | "off";
export const STATUS: Record<Status, { word: string; color: string; rank: number }> = {
  alert: { word: "Alert", color: C.ember, rank: 0 },        // red light, Break now
  break: { word: "Break", color: C.shade, rank: 1 },        // rest
  near: { word: "Near limit", color: C.amber, rank: 2 },    // amber light, break in under 2 min
  ok: { word: "OK", color: C.bone, rank: 3 },
  off: { word: "Off shift", color: C.muted, rank: 4 },
};

export const clock = (d: Date | number) =>
  new Date(d).toLocaleTimeString(undefined, { hour: "numeric", minute: "2-digit" });
