import { describe, expect, it } from "vitest";
import { openMeet } from "./openMeet";
import { eventsBySession } from "./events";
import { heatDetail } from "./heats";
import { swimDetail } from "./swimDetail";
import { awardsMedals } from "./rounds";
import {
  convertWorldAquaticsMeet,
  parseWorldAquaticsTime,
  type WorldAquaticsSnapshot,
} from "./worldAquatics";

const sampleSnapshot: WorldAquaticsSnapshot = {
  format: "world-aquatics-v1",
  competitionId: 5052,
  competition: {
    Name: "World Aquatics Swimming Championships (25m) 2026",
    City: "Beijing",
    CountryCode: "CHN",
    From: "2026-12-01T00:00:00",
    To: "2026-12-06T23:59:59",
  },
  events: [
    {
      Id: "ev-w400fr",
      DisciplineName: "Women's 400m Freestyle",
      Gender: "Women",
      Heats: [
        {
          Name: "Heats Summary",
          PhaseName: "Summary",
          IsSummary: true,
          Date: "2026-12-01",
          Time: "10:02:00",
          Results: [],
        },
        {
          Name: "Heat 1",
          UnitCode: "01",
          PhaseName: "Heats",
          Date: "2026-12-01",
          Time: "10:02:00",
          ResultStatus: "OFFICIAL",
          Results: [
            {
              PersonId: "p-mcintosh",
              GmsId: "197345",
              FirstName: "Summer",
              LastName: "MCINTOSH",
              NAT: "CAN",
              Lane: 4,
              Time: "3:55.10",
              RT: "0.72",
              Rank: 1,
              AthleteResultAge: 20,
              Splits: [
                { Distance: "50m", Time: "27.10" },
                { Distance: "100m", Time: "56.40" },
                { Distance: "400m", Time: "3:55.10" },
              ],
            },
            {
              PersonId: "p-dns",
              FirstName: "Thabo",
              LastName: "MOTSOPA",
              NAT: "LES",
              Lane: 7,
              ScoringAbbr: "DNS",
              Splits: [],
            },
          ],
        },
        {
          Name: "Final",
          UnitCode: "01",
          PhaseName: "Finals",
          Date: "2026-12-01",
          Time: "19:02:00",
          ResultStatus: "OFFICIAL",
          Results: [
            {
              PersonId: "p-mcintosh",
              GmsId: "197345",
              FirstName: "Summer",
              LastName: "MCINTOSH",
              NAT: "CAN",
              Lane: 4,
              Time: "3:50.25",
              RT: "0.74",
              Rank: 1,
              AthleteResultAge: 20,
              Splits: [
                { Distance: "25m", Time: "12.55" },
                { Distance: "50m", Time: "26.49" },
                { Distance: "400m", Time: "3:50.25" },
              ],
            },
          ],
        },
      ],
    },
    {
      // Relays are excluded from the individual meet model.
      Id: "ev-relay",
      DisciplineName: "Women's 4x100m Freestyle Relay",
      Gender: "Women",
      Heats: [
        {
          Name: "Final",
          UnitCode: "01",
          PhaseName: "Finals",
          Date: "2026-12-01",
          Time: "20:45:00",
          Results: [],
        },
      ],
    },
    {
      // Timed final split across morning slow heats and evening fast heat.
      Id: "ev-m1500",
      DisciplineName: "Men's 1500m Freestyle",
      Gender: "Men",
      Heats: [
        {
          Name: "Timed Final 1",
          UnitCode: "01",
          PhaseName: "Finals",
          Date: "2026-12-01",
          Time: "12:49:51",
          Results: [
            {
              PersonId: "p-dist",
              FullName: "WELLBROCK Florian",
              NAT: "GER",
              Lane: 4,
              Time: "14:25.30",
              Rank: 1,
              Splits: [],
            },
          ],
        },
        {
          Name: "Timed Final 4",
          UnitCode: "04",
          PhaseName: "Finals",
          Date: "2026-12-01",
          Time: "20:23:00",
          Results: [],
        },
      ],
    },
  ],
};

describe("World Aquatics converter", () => {
  it("parses World Aquatics time strings into hundredths", () => {
    expect(parseWorldAquaticsTime("12.55")).toBe(1255);
    expect(parseWorldAquaticsTime("3:50.25")).toBe(23025);
    expect(parseWorldAquaticsTime("14:25.30")).toBe(86530);
    expect(parseWorldAquaticsTime("01:02:03.45")).toBe(372345);
    expect(parseWorldAquaticsTime(null)).toBeNull();
    expect(parseWorldAquaticsTime("")).toBeNull();
  });

  it("converts a World Aquatics snapshot into a full Swimresults Meet", () => {
    const meet = convertWorldAquaticsMeet(sampleSnapshot);

    expect(meet.summary).toEqual({
      name: "World Aquatics Swimming Championships (25m) 2026",
      city: "Beijing",
      course: "SCM",
      firstDay: "2026-12-01",
      lastDay: "2026-12-01",
    });

    // Morning and evening sessions on day 1.
    expect(meet.sessions).toHaveLength(2);
    expect(meet.sessions[0]).toMatchObject({ number: 1, date: "2026-12-01", daytime: "10:02" });
    expect(meet.sessions[1]).toMatchObject({ number: 2, date: "2026-12-01", daytime: "19:02" });

    // Relays and summary heats are excluded; timed finals split cleanly into morning & evening events.
    expect(meet.events.map((e) => `${e.name} [${e.round}] S${e.session}`)).toEqual([
      "400m Freistil weiblich [PRE] S1",
      "1500m Freistil männlich [TIM] S1",
      "400m Freistil weiblich [FIN] S2",
      "1500m Freistil männlich [TIM] S2",
    ]);

    // Medal rule: prelims before a final do not award medals, the final does.
    const prelim = meet.events[0]!;
    const final = meet.events[2]!;
    expect(awardsMedals(meet, prelim)).toBe(false);
    expect(awardsMedals(meet, final)).toBe(true);

    // Swimmers are deduplicated across prelim & final, with title-cased surnames and NAT as club.
    const summer = meet.swimmers.find((s) => s.id === "p-mcintosh");
    expect(summer).toMatchObject({
      firstName: "Summer",
      lastName: "Mcintosh",
      jahrgang: 2006,
      clubs: ["CAN"],
    });
    expect(meet.clubs.map((c) => c.name)).toEqual(["CAN", "GER", "LES"]);

    // FullName fallback parses "SURNAME Firstname".
    const florian = meet.swimmers.find((s) => s.id === "p-dist");
    expect(florian).toMatchObject({ firstName: "Florian", lastName: "Wellbrock", clubs: ["GER"] });

    // Swim details, splits, reaction times, places, and DNS status work through standard meet queries.
    const detail = swimDetail(meet, "p-mcintosh", final.id, "2026-12-02T00:00");
    expect(detail?.swimTime).toBe(23025);
    expect(detail?.reactionTime).toBe(74);
    expect(detail?.splits).toEqual([
      { from: 0, to: 25, cumulative: 1255, segment: 1255 },
      { from: 25, to: 50, cumulative: 2649, segment: 1394 },
      { from: 50, to: 400, cumulative: 23025, segment: 20376 },
    ]);
    expect(detail?.places).toEqual([{ group: "Offene Wertung", place: 1 }]);

    const heat = heatDetail(meet, prelim.id, prelim.heats[0]!.id, "2026-12-02T00:00");
    expect(heat?.heat.lanes.find((l) => l.swimmer.id === "p-dns")?.status).toBe("DNS");

    // Works with eventsBySession as well.
    const bySession = eventsBySession(meet, "2026-12-02T00:00");
    expect(bySession).toHaveLength(2);
  });

  it("opens World Aquatics JSON snapshots transparently via openMeet()", () => {
    const bytes = new TextEncoder().encode(JSON.stringify(sampleSnapshot));
    const result = openMeet(bytes);
    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.meet.summary.city).toBe("Beijing");
      expect(result.meet.events).toHaveLength(4);
    }
  });

  describe("live heats", () => {
    const row = (lane: number, time?: string, rank?: number) => ({
      PersonId: `p-${lane}`,
      FullName: `LANE${lane} Swimmer`,
      NAT: "GER",
      Lane: lane,
      ...(time ? { Time: time, Rank: rank } : {}),
      Splits: [],
    });
    const live = (heat1Status: string, heat1Rows: object[], heat2Status = "START_LIST", heat2Rows = [row(1), row(2)]) =>
      convertWorldAquaticsMeet({
        ...sampleSnapshot,
        events: [
          {
            Id: "ev-w100fr",
            DisciplineName: "Women's 100m Freestyle",
            Gender: "Women",
            Heats: [
              { Name: "Heat 1", UnitCode: "01", PhaseName: "Heats", Date: "2026-12-04", Time: "10:00:00", ResultStatus: heat1Status, Results: heat1Rows },
              { Name: "Heat 2", UnitCode: "02", PhaseName: "Heats", Date: "2026-12-04", Time: "10:05:00", ResultStatus: heat2Status, Results: heat2Rows },
            ],
          },
        ],
      } as WorldAquaticsSnapshot);

    it("marks heats provisional or official only once results are published", () => {
      const startList = live("START_LIST", [row(1), row(2)]);
      expect(startList.events[0]!.heats.map((h) => h.resultStatus)).toEqual([undefined, undefined]);

      const provisional = live("UNOFFICIAL", [row(1, "53.10", 2), { ...row(2), ScoringAbbr: "DNS" }, row(3, "52.90", 1)]);
      expect(provisional.events[0]!.heats.map((h) => h.resultStatus)).toEqual(["provisional", undefined]);

      const official = live("OFFICIAL", [row(1, "53.10", 2), row(3, "52.90", 1)]);
      expect(official.events[0]!.heats[0]!.resultStatus).toBe("official");
    });

    it("shows a published heat as finished before the next heat's scheduled start", () => {
      const meet = live("UNOFFICIAL", [row(1, "53.10", 2), { ...row(2), ScoringAbbr: "DNS" }, row(3, "52.90", 1)]);
      const event = meet.events[0]!;
      // The schedule alone would still call heat 1 running at 10:02.
      const detail = heatDetail(meet, event.id, event.heats[0]!.id, "2026-12-04T10:02");
      expect(detail?.heat.state).toBe("finished");
      expect(detail?.heat.resultStatus).toBe("provisional");
      const lanes = detail!.heat.lanes;
      expect(lanes.map((l) => l.swimTime)).toEqual([5310, null, 5290]);
      expect(lanes[1]!.status).toBe("DNS");
      // Overall places wait until every heat of the event is published.
      expect(lanes.every((l) => l.places.length === 0)).toBe(true);

      const heat2 = heatDetail(meet, event.id, event.heats[1]!.id, "2026-12-04T10:02");
      expect(heat2?.heat.state).toBe("scheduled");
      expect(heat2?.heat.resultStatus).toBeNull();
    });

    it("shows places once every heat of the event is published", () => {
      const meet = live("OFFICIAL", [row(1, "53.10", 2)], "UNOFFICIAL", [row(1, "52.90", 1)]);
      const event = meet.events[0]!;
      const detail = heatDetail(meet, event.id, event.heats[0]!.id, "2026-12-04T10:06");
      expect(detail?.heat.lanes[0]!.places).toEqual([{ group: "Offene Wertung", place: 2 }]);
    });

    it("keeps heat and event ids stable from start list to corrected result", () => {
      const before = live("START_LIST", [row(1), row(2)]);
      const after = live("OFFICIAL", [row(1, "53.10", 1), row(2, "53.20", 2)]);
      expect(after.events.map((e) => [e.id, e.heats.map((h) => h.id)])).toEqual(
        before.events.map((e) => [e.id, e.heats.map((h) => h.id)]),
      );
    });
  });
});

