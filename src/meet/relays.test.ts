import { describe, expect, it } from "vitest";
import { eventsBySession, heatDetail, openMeet } from "./index";
import { lenexMeet } from "./testing/lenexFixture";
import { convertWorldAquaticsMeet } from "./worldAquatics";
import aquatics from "../../ios/Tests/Parity/relay.wa.json";

const before = "2026-12-01T08:00";
const after = "2026-12-02T00:00";

const lenex = () => openMeet(lenexMeet({
  sessions: `<SESSION number="1" date="2026-12-01" daytime="09:00"><EVENTS>
    <EVENT eventid="relay" number="9" gender="X">
      <SWIMSTYLE stroke="MEDLEY" relaycount="4" distance="50" />
      <HEATS><HEAT heatid="h1" number="1" /></HEATS>
      <AGEGROUPS><AGEGROUP name="Offen"><RANKINGS><RANKING resultid="r1" place="1" /></RANKINGS></AGEGROUP></AGEGROUPS>
    </EVENT>
  </EVENTS></SESSION>`,
  clubs: `<CLUB name="SV Test">
    <ATHLETES>
      <ATHLETE athleteid="a1" firstname="Kim" lastname="Muster" license="123" />
      <ATHLETE athleteid="a2" firstname="Kim" lastname="Muster" license="123" />
    </ATHLETES>
    <RELAYS>
      <RELAY number="1">
        <ENTRIES><ENTRY eventid="relay" heatid="h1" lane="4" entrytime="00:02:00.00" /></ENTRIES>
        <RESULTS><RESULT resultid="r1" eventid="relay" lane="3" swimtime="00:01:56.00" reactiontime="+60">
          <RELAYPOSITIONS>
            <RELAYPOSITION number="2" athleteid="missing" reactiontime="-2" />
            <RELAYPOSITION number="1" athleteid="a2" />
          </RELAYPOSITIONS>
          <SPLITS>
            <SPLIT distance="50" swimtime="00:00:30.00" />
            <SPLIT distance="100" swimtime="00:01:03.00" />
            <SPLIT distance="150" swimtime="00:01:31.00" />
          </SPLITS>
        </RESULT></RESULTS>
      </RELAY>
      <RELAY number="2"><ENTRIES><ENTRY eventid="relay" heatid="h1" lane="5">
        <RELAYPOSITIONS><RELAYPOSITION number="1" athleteid="a1" /></RELAYPOSITIONS>
      </ENTRY></ENTRIES></RELAY>
    </RELAYS>
  </CLUB>`,
}));

describe("relay heats", () => {
  it("merges LENEX entries and results, with ordered legs and no synthetic swims", () => {
    const result = lenex();
    if (!result.ok) throw new Error(result.error);
    const { meet } = result;
    expect(meet.swims).toEqual([]);
    expect(meet.events[0]).toMatchObject({ name: "4x50m Lagen mixed", relayCount: 4, distance: 200 });
    expect(eventsBySession(meet, after)[0]?.events[0]).toMatchObject({ hasResults: true });
    const teams = heatDetail(meet, "relay", "h1", after)?.heat.teams;
    expect(teams).toHaveLength(2);
    expect(teams?.[0]).toMatchObject({
      club: "SV Test", number: 1, lane: 3, entryTime: 12000, swimTime: 11600,
      places: [{ group: "Offen", place: 1 }],
      legs: [
        { number: 1, swimmer: { id: "a1" }, stroke: "BACK", splitTime: 3000, reactionTime: 60 },
        { number: 2, swimmer: null, stroke: "BREAST", splitTime: 3300, reactionTime: -2 },
        { number: 3, swimmer: null, stroke: "FLY", splitTime: 2800 },
        { number: 4, swimmer: null, stroke: "FREE", splitTime: 2500 },
      ],
    });
    expect(teams?.[1]?.legs[0]?.swimmer?.id).toBe("a1");
    expect(heatDetail(meet, "relay", "h1", before)?.heat.teams?.[0]).toMatchObject({
      swimTime: null, places: [], legs: Array.from({ length: 4 }, () => ({ splitTime: null, reactionTime: null })),
    });
  });

  it("uses World Aquatics team rows and per-leg durations rather than cumulative times", () => {
    const meet = convertWorldAquaticsMeet({ ...aquatics, format: "world-aquatics-v1" });
    expect(meet.swims).toEqual([]);
    expect(meet.swimmers).toHaveLength(4);
    const final = meet.events.find((event) => event.round === "FIN")!;
    const teams = heatDetail(meet, final.id, final.heats[0]!.id, after)?.heat.teams;
    expect(teams?.[0]).toMatchObject({ name: "Germany", swimTime: 11590, places: [{ place: 1 }] });
    expect(teams?.[0]?.legs.map((leg) => leg.splitTime)).toEqual([3015, 3315, 2775, 2485]);
    expect(teams?.[0]?.legs[1]?.reactionTime).toBe(-2);
    expect(teams?.[1]).toMatchObject({ club: "AUT", status: "DSQ", swimTime: null });
  });
});
