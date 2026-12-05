export type Stripe = { s: number; rest: boolean };
export type Band = { connected: boolean | null; worn: boolean | null; battery: number | null };
export type LogEntry = { minute: number | null; msg: string; ts: number };

export type Shift = {
  type: "state";
  worker: string;
  shift_state: "off" | "working" | "alert" | "break" | "cleared";
  minute: number | null;
  heart_rate: number | null;
  core_temp: number | null;
  strain: number | null;
  strain_zone: string | null;
  next_break_min: number | null;
  work_min: number | null;
  rest_min: number | null;
  block_start: number;
  cleared_in_min: number | null;
  hr_cap: number;
  stripes: Stripe[];
  path: [number, number, number][];
  break_hr: number[];
  rate: number;
  last_reading_age_s: number | null;
  band: Band;
  checkin: boolean;
  log: LogEntry[];
  escalation?: "lead" | "calling" | null;
  alerts_log?: { minute: number | null; reason: string; outcome: string | null; ts?: number; kind?: string }[];
  cone?: [number, number, number, number][];   // [minute, core, lo, hi]
  break_kind?: "reset" | "cooldown" | null;
  break_from?: "lead" | "worker" | null;
  break_min?: number | null;
  breathing?: number | null;
  spo2?: number | null;
  led?: { color: string; blink: boolean };
  band_source?: "band" | "backup";       // shown on /presenter only
  ts: number;
};

export type Night = { date: string; score: number | null; sick: boolean; reason: string | null };
export type Driver = { name: string; value: number | null; normal: number | null; unit: string; worse: boolean };
export type Wearer = {
  w: number; label: string; me: boolean; nights: number; date: string | null; score: number | null;
  band: string | null; sick: boolean; history: Night[]; drivers: Driver[];
  device: { battery: number | null; last_sync: string | null };
};
export type Crew = { as_of?: string; count: number; wearers: Wearer[] };
export type Heat = {
  heat_index_f: number; band: string; label: string; place?: string; peak_f?: number;
  hourly?: { hour: string; heat_index_f: number }[];
};
export type ShiftEvent = { type: "event"; event: string; minute?: number; hr?: number; status?: string; message?: string };
