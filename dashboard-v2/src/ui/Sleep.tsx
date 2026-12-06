import type { ReactNode } from "react";

/** Sleep as "7 hr 11 min": the numbers large, the units small. */
export function sleepDur(minutes: number): ReactNode {
  const h = Math.floor(minutes / 60), m = Math.round(minutes % 60);
  return <>{h}<small className="u">hr</small>{m}<small className="u">min</small></>;
}
