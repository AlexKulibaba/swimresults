import { relayLegStroke, type Heat, type HeatResultStatus, type Meet, type MeetEvent, type Place, type RelayRecord, type Round, type Session, type Split, type Swimmer, type SwimRecord } from "./model";

export interface WorldAquaticsCompetitionPayload {
  Id?: string;
  Name: string;
  OfficialName?: string;
  From?: string;
  To?: string;
  City?: string;
  CountryCode?: string;
  EventTypeName?: string;
  Sports?: {
    Code: string;
    Name?: string;
    DisciplineList?: {
      Id: string;
      Name?: string;
      Gender?: string;
      DisciplineName: string;
    }[];
  }[];
}

export interface WorldAquaticsEventPayload {
  Id: string;
  DisciplineName: string;
  Gender?: string;
  SportCode?: string;
  Heats?: WorldAquaticsHeatPayload[];
}

export interface WorldAquaticsHeatPayload {
  Name: string;
  UnitCode?: string;
  PhaseId?: string;
  PhaseCode?: string;
  PhaseName?: string;
  Order?: number | null;
  Date?: string | null;
  Time?: string | null;
  IsSummary?: boolean;
  ResultStatus?: string | null;
  Results?: WorldAquaticsResultPayload[];
}

export interface WorldAquaticsResultPayload {
  ResultId?: string;
  PersonId?: string;
  GmsId?: string;
  FirstName?: string;
  LastName?: string;
  FullName?: string;
  NAT?: string;
  NATName?: string;
  SubResults?: (WorldAquaticsResultPayload & { SubResultTime?: string | null })[];
  Lane?: number | null;
  Time?: string | null;
  RT?: string | null;
  Rank?: number | null;
  HeatRank?: number | null;
  ScoringAbbr?: string | null;
  AthleteResultAge?: number | null;
  Splits?: {
    Distance?: string;
    Time?: string;
    Order?: number;
  }[];
}

/**
 * Self-contained JSON snapshot format for a World Aquatics competition, directly openable by `openMeet`.
 * Produced either by `scripts/fetch-world-aquatics.mjs` or by the live World Aquatics loader.
 */
export interface WorldAquaticsSnapshot {
  format: "world-aquatics-v1";
  competitionId: number;
  fetchedAt?: string;
  competition: WorldAquaticsCompetitionPayload;
  events: WorldAquaticsEventPayload[];
}

const STROKE_MAP: Record<string, { code: string; german: string }> = {
  freestyle: { code: "FREE", german: "Freistil" },
  backstroke: { code: "BACK", german: "Rücken" },
  breaststroke: { code: "BREAST", german: "Brust" },
  butterfly: { code: "FLY", german: "Schmetterling" },
  medley: { code: "MEDLEY", german: "Lagen" },
  "individual medley": { code: "MEDLEY", german: "Lagen" },
};

const GENDER_MAP: Record<string, { code: string; german: string }> = {
  women: { code: "F", german: "weiblich" },
  men: { code: "M", german: "männlich" },
  mixed: { code: "X", german: "mixed" },
};

/** Checks whether a parsed JSON object is a `WorldAquaticsSnapshot`. */
export function isWorldAquaticsSnapshot(value: unknown): value is WorldAquaticsSnapshot {
  if (!value || typeof value !== "object") return false;
  const obj = value as Record<string, unknown>;
  return (
    obj.format === "world-aquatics-v1" &&
    typeof obj.competition === "object" &&
    obj.competition !== null &&
    Array.isArray(obj.events)
  );
}

/** Converts a World Aquatics competition + per-discipline event payloads into a Swimresults `Meet`. */
export function convertWorldAquaticsMeet(snapshot: WorldAquaticsSnapshot): Meet {
  const { competition, events: rawEvents } = snapshot;

  // Detect course (25m SCM vs 50m LCM) from competition name/type.
  const titleText = `${competition.Name ?? ""} ${competition.EventTypeName ?? ""}`;
  const course = /\(25m\)|short\s*course/i.test(titleText) ? "SCM" : "LCM";

  const meetYear = Number((competition.From ?? "").slice(0, 4)) || new Date().getFullYear();

  // Group non-summary heats into (discipline, phase, sessionSlot).
  // Timed finals with slow morning heats + fast evening heat split cleanly into their respective sessions.
  interface PhaseGroup {
    key: string;
    disciplineId: string;
    disciplineName: string;
    gender: string;
    stroke: string;
    distance: number;
    relayCount: number;
    germanBaseName: string;
    round: Round;
    date: string;
    isEvening: boolean;
    earliestTime: string;
    heats: WorldAquaticsHeatPayload[];
  }

  const groups = new Map<string, PhaseGroup>();

  for (const ev of rawEvents) {
    const parsed = parseDiscipline(ev.DisciplineName);
    if (!parsed) continue;

    for (const heat of ev.Heats ?? []) {
      if (heat.IsSummary || heat.PhaseName === "Summary") continue;
      const date = heat.Date?.slice(0, 10);
      if (!date) continue;

      const time = normalizeClockTime(heat.Time) ?? "09:00";
      const isEvening = Number(time.slice(0, 2)) >= 16;
      const round = mapPhaseToRound(heat.PhaseName, heat.Name);

      // Keep heats of the same discipline + round in the same session together.
      // (For 800m/1500m timed finals, morning slow heats and the evening fast heat stay in their own sessions.)
      const key = `${ev.Id}|${round}|${date}|${isEvening ? "E" : "M"}`;
      let group = groups.get(key);
      if (!group) {
        group = {
          key,
          disciplineId: ev.Id,
          disciplineName: ev.DisciplineName,
          gender: parsed.gender,
          stroke: parsed.stroke,
          distance: parsed.distance,
          relayCount: parsed.relayCount,
          germanBaseName: parsed.germanName,
          round,
          date,
          isEvening,
          earliestTime: time,
          heats: [],
        };
        groups.set(key, group);
      }
      if (time < group.earliestTime) group.earliestTime = time;
      group.heats.push(heat);
    }
  }

  if (groups.size === 0) {
    throw new Error("World Aquatics snapshot contains no scheduled heats");
  }

  // Build ordered sessions: (date, morning/evening).
  const sessionKeyOrder = [...new Set([...groups.values()].map((g) => `${g.date}|${g.isEvening ? "1" : "0"}`))].sort();
  const sessionNumberOf = new Map<string, number>();
  const sessions: Session[] = sessionKeyOrder.map((key, idx) => {
    const [date] = key.split("|");
    const number = idx + 1;
    sessionNumberOf.set(key, number);
    const earliest = [...groups.values()]
      .filter((g) => `${g.date}|${g.isEvening ? "1" : "0"}` === key)
      .map((g) => g.earliestTime)
      .sort()[0];
    return {
      number,
      date: date!,
      daytime: earliest ?? null,
    };
  });

  // Sort phase groups chronologically by session, then earliest heat start time.
  const orderedGroups = [...groups.values()].sort((a, b) => {
    const sa = sessionNumberOf.get(`${a.date}|${a.isEvening ? "1" : "0"}`)!;
    const sb = sessionNumberOf.get(`${b.date}|${b.isEvening ? "1" : "0"}`)!;
    if (sa !== sb) return sa - sb;
    return a.earliestTime.localeCompare(b.earliestTime) || a.disciplineName.localeCompare(b.disciplineName);
  });

  const swimmersById = new Map<string, Swimmer>();
  const clubNames = new Set<string>();
  const events: MeetEvent[] = [];
  const swims: SwimRecord[] = [];
  const relays: RelayRecord[] = [];
  const orderInSession = new Map<number, number>();

  orderedGroups.forEach((group, eventIndex) => {
    const sessionNum = sessionNumberOf.get(`${group.date}|${group.isEvening ? "1" : "0"}`)!;
    const order = (orderInSession.get(sessionNum) ?? 0) + 1;
    orderInSession.set(sessionNum, order);

    const eventId = `wa-${group.key}`;

    // Sort heats by UnitCode / Order / Name so Heat 1..N are in ascending order.
    const sortedHeats = [...group.heats].sort((a, b) => {
      const ua = Number(a.UnitCode ?? a.Order ?? 0);
      const ub = Number(b.UnitCode ?? b.Order ?? 0);
      if (ua !== ub) return ua - ub;
      return (a.Time ?? "").localeCompare(b.Time ?? "");
    });

    const heats: Heat[] = sortedHeats.map((h, hIdx) => {
      const num = Number(h.UnitCode) || hIdx + 1;
      const heatId = `${eventId}-h${num}`;
      const daytime = normalizeClockTime(h.Time);
      let published = false;

      for (const [index, row] of (h.Results ?? []).entries()) {
        const swimTime = parseWorldAquaticsTime(row.Time);
        const reactionTime = parseReactionTime(row.RT);
        const status = mapStatus(row.ScoringAbbr, swimTime);
        const splits: Split[] = (row.Splits ?? [])
          .map((sp) => {
            const dist = parseSplitDistance(sp.Distance);
            const t = parseWorldAquaticsTime(sp.Time);
            return dist !== null && t !== null ? { distance: dist, time: t } : null;
          })
          .filter((sp): sp is Split => sp !== null)
          .sort((a, b) => a.distance - b.distance);

        if (swimTime !== null || (status !== null && status !== "WDR")) published = true;

        const places: Place[] = [];
        if (typeof row.Rank === "number" && row.Rank > 0) {
          places.push({ group: "Offene Wertung", place: row.Rank });
        }

        if (group.relayCount > 1) {
          const club = row.NAT?.trim() || "INT";
          clubNames.add(club);
          relays.push({
            id: `wa-${heatId}-${index}`, eventId, club, name: row.NATName?.trim() || row.FullName?.trim() || null,
            number: null, heatId, lane: typeof row.Lane === "number" ? row.Lane : null,
            status, entryTime: null, swimTime, places,
            legs: Array.from({ length: group.relayCount }, (_, leg) => {
              const member = row.SubResults?.[leg];
              const swimmer = member && (member.PersonId || member.GmsId || member.FullName || member.FirstName || member.LastName)
                ? upsertSwimmer(swimmersById, clubNames, { ...member, NAT: member.NAT?.trim() || club }, meetYear)
                : null;
              return {
                number: leg + 1, swimmerId: swimmer?.id ?? null,
                stroke: relayLegStroke(group.stroke, leg + 1),
                splitTime: parseWorldAquaticsTime(member?.SubResultTime),
                reactionTime: parseReactionTime(member?.RT),
              };
            }),
          });
          continue;
        }
        const swimmer = upsertSwimmer(swimmersById, clubNames, row, meetYear);
        swims.push({
          swimmerId: swimmer.id,
          eventId,
          club: row.NAT?.trim() || "INT",
          heatId,
          lane: typeof row.Lane === "number" ? row.Lane : null,
          status,
          entryTime: null,
          swimTime,
          reactionTime,
          splits,
          places,
        });
      }

      // Official once World Aquatics marks it so; provisional while published results await that.
      const resultStatus: HeatResultStatus | null =
        h.ResultStatus === "OFFICIAL" ? "official" : published ? "provisional" : null;
      return resultStatus ? { id: heatId, number: num, daytime, resultStatus } : { id: heatId, number: num, daytime };
    });

    events.push({
      id: eventId,
      number: eventIndex + 1,
      order,
      session: sessionNum,
      name: group.germanBaseName,
      round: group.round,
      gender: group.gender,
      stroke: group.stroke,
      distance: group.distance,
      ...(group.relayCount > 1 ? { relayCount: group.relayCount } : {}),
      daytime: group.earliestTime,
      heats,
    });
  });

  const days = sessions.map((s) => s.date).sort();

  return {
    summary: {
      name: competition.OfficialName || competition.Name || "World Aquatics Championships",
      city: competition.City || competition.CountryCode || "",
      course,
      firstDay: days[0]!,
      lastDay: days[days.length - 1]!,
    },
    clubs: [...clubNames].sort().map((name) => ({ name })),
    swimmers: [...swimmersById.values()],
    sessions,
    events,
    swims,
    relays,
  };
}

function upsertSwimmer(
  map: Map<string, Swimmer>,
  clubNames: Set<string>,
  row: WorldAquaticsResultPayload,
  meetYear: number,
): Swimmer {
  const club = row.NAT?.trim() || "INT";
  clubNames.add(club);

  const id = row.PersonId || row.GmsId || `${club}:${row.FullName ?? "unknown"}`;
  const existing = map.get(id);
  if (existing) {
    if (!existing.clubs.includes(club)) existing.clubs.push(club);
    return existing;
  }

  const { firstName, lastName } = splitName(row);
  const jahrgang =
    typeof row.AthleteResultAge === "number" && row.AthleteResultAge > 0
      ? meetYear - row.AthleteResultAge
      : null;

  const swimmer: Swimmer = {
    id,
    firstName,
    lastName,
    jahrgang,
    clubs: [club],
    license: row.GmsId ?? row.PersonId ?? null,
  };
  map.set(id, swimmer);
  return swimmer;
}

function splitName(row: WorldAquaticsResultPayload): { firstName: string; lastName: string } {
  if (row.FirstName && row.LastName) {
    return { firstName: row.FirstName.trim(), lastName: titleCaseSurname(row.LastName.trim()) };
  }
  const full = (row.FullName ?? "").trim();
  if (!full) return { firstName: "", lastName: "Unbekannt" };
  const parts = full.split(/\s+/);
  if (parts.length === 1) return { firstName: "", lastName: titleCaseSurname(parts[0]!) };
  // World Aquatics FullName is typically "LASTNAME Firstname" (uppercase surname first).
  const upperIdx = parts.findIndex((p) => p !== p.toUpperCase());
  if (upperIdx > 0) {
    return {
      lastName: titleCaseSurname(parts.slice(0, upperIdx).join(" ")),
      firstName: parts.slice(upperIdx).join(" "),
    };
  }
  return { firstName: parts.slice(0, -1).join(" "), lastName: titleCaseSurname(parts.at(-1)!) };
}

function titleCaseSurname(raw: string): string {
  if (raw !== raw.toUpperCase()) return raw;
  return raw
    .toLowerCase()
    .replace(/(^|[\s'-])(\p{L})/gu, (_, sep: string, ch: string) => `${sep}${ch.toUpperCase()}`);
}

function parseDiscipline(
  disciplineName: string,
): { gender: string; stroke: string; distance: number; relayCount: number; germanName: string } | null {
  const match = disciplineName.match(/^(Women|Men|Mixed)(?:'s)?\s+(?:(\d+)\s*[x×]\s*)?(\d+)m\s+(.+)$/i);
  if (!match) return null;

  const genderKey = match[1]!.toLowerCase();
  const relayCount = Number(match[2] ?? 1);
  const legDistance = Number(match[3]);
  const distance = relayCount * legDistance;
  const strokeKey = match[4]!.trim().toLowerCase().replace(/\s+relay$/, "");
  const genderInfo = GENDER_MAP[genderKey];
  const strokeInfo = STROKE_MAP[strokeKey];
  if (!genderInfo || !strokeInfo || relayCount < 1 || relayCount > 16 || legDistance < 1 || legDistance > 1_000_000) return null;

  return {
    gender: genderInfo.code,
    stroke: strokeInfo.code,
    distance,
    relayCount,
    germanName: `${relayCount > 1 ? `${relayCount}x` : ""}${legDistance}m ${strokeInfo.german} ${genderInfo.german}`,
  };
}

function mapPhaseToRound(phaseName?: string, heatName?: string): Round {
  const p = (phaseName ?? "").toLowerCase();
  const h = (heatName ?? "").toLowerCase();
  if (h.includes("timed final")) return "TIM";
  if (p.includes("semi")) return "SEM";
  if (p.includes("final")) return "FIN";
  if (p.includes("heat") || p.includes("prelim")) return "PRE";
  return "TIM";
}

function normalizeClockTime(raw?: string | null): string | null {
  if (!raw) return null;
  const m = raw.match(/^(\d{2}):(\d{2})/);
  return m ? `${m[1]}:${m[2]}` : null;
}

/** Parses World Aquatics time strings like "23.45", "3:50.25", "14:32.10" or "01:02:03.45" into hundredths. */
export function parseWorldAquaticsTime(raw?: string | null): number | null {
  if (!raw) return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;

  const parts = trimmed.split(":");
  if (parts.length === 1) {
    const secs = Number(parts[0]);
    return Number.isFinite(secs) && secs > 0 ? Math.round(secs * 100) : null;
  }
  if (parts.length === 2) {
    const mins = Number(parts[0]);
    const secs = Number(parts[1]);
    if (!Number.isFinite(mins) || !Number.isFinite(secs)) return null;
    const total = Math.round((mins * 60 + secs) * 100);
    return total > 0 ? total : null;
  }
  if (parts.length === 3) {
    const hrs = Number(parts[0]);
    const mins = Number(parts[1]);
    const secs = Number(parts[2]);
    if (!Number.isFinite(hrs) || !Number.isFinite(mins) || !Number.isFinite(secs)) return null;
    const total = Math.round((hrs * 3600 + mins * 60 + secs) * 100);
    return total > 0 ? total : null;
  }
  return null;
}

function parseReactionTime(raw?: string | null): number | null {
  if (!raw) return null;
  const n = Number(raw.trim().replace("+", ""));
  return Number.isFinite(n) ? Math.round(n * 100) : null;
}

function parseSplitDistance(raw?: string): number | null {
  if (!raw) return null;
  const m = raw.match(/(\d+)/);
  return m ? Number(m[1]) : null;
}

function mapStatus(scoringAbbr: string | null | undefined, swimTime: number | null): string | null {
  if (swimTime !== null) return null;
  const code = scoringAbbr?.trim().toUpperCase();
  if (!code) return null;
  if (code === "DQ") return "DSQ";
  return code;
}
