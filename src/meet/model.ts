/** LENEX course code, e.g. "SCM" (25 m) or "LCM" (50 m). */
export type Course = "SCM" | "LCM" | (string & {});

/** LENEX round code, e.g. "PRE" (prelim), "FIN" (final) or "TIM" (timed final). */
export type Round = "PRE" | "FIN" | "TIM" | (string & {});

/** LENEX status of a swim without a valid time, e.g. "DNS", "DSQ" or "WDR". */
export type SwimStatus = "DNS" | "DSQ" | "WDR" | (string & {});

export interface MeetSummary {
  name: string;
  city: string;
  course: Course;
  /** ISO date of the first session. */
  firstDay: string;
  /** ISO date of the last session. */
  lastDay: string;
}

/** One person; entries with the same license for several clubs are merged into one swimmer. */
export interface Swimmer {
  /** The LENEX athlete id of the person's first entry, unique within one meet. */
  id: string;
  firstName: string;
  lastName: string;
  /** Birth year; null when the meet file has no birthdate. */
  jahrgang: number | null;
  /** Every club the swimmer starts for at this meet, in file order; usually one. */
  clubs: string[];
  /** Registration number with the national federation (e.g. DSV-ID); the same across meets. */
  license: string | null;
}

export interface Club {
  /** Clubs are identified by name. */
  name: string;
}

export interface Session {
  number: number;
  /** ISO date. */
  date: string;
  /** Scheduled start, "HH:MM". */
  daytime: string | null;
}

export interface Heat {
  id: string;
  number: number;
  /** Scheduled start, "HH:MM". */
  daytime: string | null;
  /**
   * Set once live timing has published the heat's results; absent for meet files and for
   * heats still on the start list. Provisional results may still be corrected.
   */
  resultStatus?: HeatResultStatus;
}

export type HeatResultStatus = "official" | "provisional";

/** An individual or relay event. */
export interface MeetEvent {
  id: string;
  number: number;
  /** Position within its session. */
  order: number;
  session: number;
  name: string;
  round: Round;
  /** LENEX gender code: "F", "M" or "X". */
  gender: string;
  /** LENEX stroke code, e.g. "FREE" or "MEDLEY". */
  stroke: string;
  /** Total metres, including all legs for a relay. */
  distance: number;
  /** Present only for relays. */
  relayCount?: number;
  /** Scheduled start, "HH:MM". */
  daytime: string | null;
  heats: Heat[];
}

/** A cumulative time at a measured distance. */
export interface Split {
  distance: number;
  /** Hundredths of a second. */
  time: number;
}

/** The meet's own place for a swim in one of its scoring groups. */
export interface Place {
  group: string;
  place: number;
}

/** One swimmer's appearance in one event, merged from the entry and the result. */
export interface SwimRecord {
  swimmerId: string;
  eventId: string;
  /** The club this swim is started for. */
  club: string;
  heatId: string | null;
  lane: number | null;
  status: SwimStatus | null;
  /** Hundredths of a second, as entered; in finals this is usually the prelim time. */
  entryTime: number | null;
  /** Hundredths of a second. */
  swimTime: number | null;
  /** Hundredths of a second; negative for a start before the signal. */
  reactionTime: number | null;
  /** Measured splits in file order. */
  splits: Split[];
  places: Place[];
}

export interface RelayLeg {
  number: number;
  swimmerId: string | null;
  stroke: string;
  /** Duration of this leg, not the cumulative team time (hundredths). */
  splitTime: number | null;
  /** Start or takeover time in hundredths. */
  reactionTime: number | null;
}

export interface RelayRecord {
  id: string;
  eventId: string;
  club: string;
  name: string | null;
  number: number | null;
  heatId: string | null;
  lane: number | null;
  status: SwimStatus | null;
  entryTime: number | null;
  swimTime: number | null;
  places: Place[];
  legs: RelayLeg[];
}

export function relayLegStroke(stroke: string, number: number): string {
  return stroke === "MEDLEY" ? (["BACK", "BREAST", "FLY", "FREE"][number - 1] ?? stroke) : stroke;
}

export interface Meet {
  summary: MeetSummary;
  clubs: Club[];
  swimmers: Swimmer[];
  sessions: Session[];
  events: MeetEvent[];
  swims: SwimRecord[];
  relays?: RelayRecord[];
}
