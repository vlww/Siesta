export type Stripe = { s: number; rest: boolean };
export type Band = { connected: boolean | null; worn: boolean | null; battery: number | null };
export type LogEntry = { minute: number | null; msg: string; ts: number };
export type AlertEntry = { minute: number | null; reason: string; outcome: string | null; ts?: number; kind?: string };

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
  path: [number, number, number][];      // [minute, core est., hr]
  secs?: [number, number][];             // [minute, hr] per band reading (~1/s), thinned
  break_hr: number[];
  rate: number;
  last_reading_age_s: number | null;
  band: Band;
  checkin: boolean;
  log: LogEntry[];
  escalation?: "lead" | "calling" | null;
  alerts_log?: AlertEntry[];
  cone?: [number, number, number, number][];   // [minute, core, lo, hi]
  break_kind?: "reset" | "cooldown" | null;
  break_from?: "lead" | "self" | null;
  break_min?: number | null;
  hrv?: number | null;
  breathing?: number | null;
  spo2?: number | null;
  led?: { color: string; blink: boolean };
  band_source?: "band" | "backup";       // shown on /presenter only
  ts: number;
};

export type Signals = { asleep: number | null; rhr: number | null; hrv: number | null; rr: number | null };
export type Night = { date: string; score: number | null; sick: boolean; reason: string | null; signals?: Signals };
export type Driver = { name: string; value: number | null; normal: number | null; unit: string; worse: boolean };
export type Wearer = {
  w: number; label: string; me: boolean; nights: number; date: string | null; score: number | null;
  band: string | null; sick: boolean; history: Night[]; drivers: Driver[]; normal?: Signals;
  device: { battery: number | null; last_sync: string | number | null };
  hr_limit?: number | null;
};
export type Crew = { as_of?: string; source?: string; count: number; wearers: Wearer[] };
export type Heat = {
  heat_index_f: number; band: string; label: string; place?: string; peak_f?: number; source?: string;
  hourly?: { hour: string; heat_index_f: number }[];
};
export type HourHeat = { hour: number; hi: number; eff: number; zone: string };
export type Today = { hours: HourHeat[]; heat: { now: number; label?: string; band?: string }; score?: number };

/** GET /api/crew/biometrics: each wearer's real heart rate today, 5-min averages. */
export type BioWearer = { w: number; points: [number, number][]; last_ts: number | null };
export type Bio = { fetched_at: number | null; fresh: boolean; window_h: number; bucket_min: number; wearers: BioWearer[] };

export type Health = {
  backend: boolean; phone: boolean; band: boolean; band_source: string; api: boolean; twilio: boolean; heat: string;
  api_detail: { crew: string | null; biometrics_age_s: number | null; wearers_with_hr: number };
};
export type ShiftEvent = { type: "event"; event: string; minute?: number; hr?: number; status?: string; message?: string };
