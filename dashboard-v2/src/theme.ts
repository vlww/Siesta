import { scaleLinear } from "d3-scale";

export const C = {
  bg: "#110807", surface: "#1b0e0b", rule: "#33201b", bone: "#f3e9df", muted: "#a8968c",
  brand: "#6d1530", amber: "#f2b45a", orange: "#ef7a2a", ember: "#e0401c", crimson: "#b0120c", shade: "#8db7b9",
};

/** Heat strain 0-10 on the heat ramp. */
export const strainColor = scaleLinear<string>()
  .domain([0, 3, 5, 7, 9]).range(["#4a2c1c", C.amber, C.orange, C.ember, C.crimson]).clamp(true);

/** Core temp (est.) on the heat ramp. */
export const coreColor = scaleLinear<string>()
  .domain([37.0, 37.6, 38.0, 38.5, 39.2]).range([C.amber, C.amber, C.orange, C.ember, C.crimson]).clamp(true);

/** Heat readiness: low = hot colors, good = shade. */
export const readinessColor = scaleLinear<string>()
  .domain([40, 55, 68, 80, 90]).range([C.crimson, C.ember, C.orange, "#c9a46a", C.shade]).clamp(true);

export const zoneName = (z: string | null | undefined) =>
  z ? z.charAt(0).toUpperCase() + z.slice(1) : "";

export const readinessWord = (s: number | null | undefined) =>
  s == null ? "" : s >= 75 ? "Good" : s >= 55 ? "Fair" : "Low";
