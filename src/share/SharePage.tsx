import { useEffect, useState } from "react";
import { formatDay, formatEventName } from "../ui/format";
import { ThemeToggle } from "../ui/ThemeToggle";
import { createShareCalendar, formatShareSwimTime, upcomingCalendarStarts } from "./ics";
import { decodeSharePayload, type SharePayloadV1, type ShareSwimV1 } from "./payload";
import "./share.css";

function groupStarts(starts: ShareSwimV1[]): Map<string, ShareSwimV1[]> {
  const days = new Map<string, ShareSwimV1[]>();
  const ordered = [...starts].sort((a, b) => a.d.localeCompare(b.d) || (a.t ?? "24:00").localeCompare(b.t ?? "24:00"));
  for (const swim of ordered) {
    const day = days.get(swim.d);
    if (day) day.push(swim);
    else days.set(swim.d, [swim]);
  }
  return days;
}

function downloadCalendar(payload: SharePayloadV1) {
  const calendar = new Blob([createShareCalendar(payload)], { type: "text/calendar;charset=utf-8" });
  const url = URL.createObjectURL(calendar);
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = "swimresults-starts.ics";
  document.body.append(anchor);
  anchor.click();
  anchor.remove();
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function StartRow({ swim }: { swim: ShareSwimV1 }) {
  return (
    <li className="share-start">
      <span className="share-start__slot">
        {swim.t ? <time dateTime={`${swim.d}T${swim.t}`}>{swim.t}</time> : <span aria-label="Keine Startzeit">–</span>}
        {swim.wk !== undefined && <small>WK {swim.wk}</small>}
      </span>
      <div>
        <h3>{swim.r ? formatEventName(swim.n) || swim.n : swim.n}</h3>
        <div className="share-facts">
          {swim.r && <span>{swim.r}</span>}
          {swim.h !== undefined && <span>Lauf {swim.h}</span>}
          {swim.l !== undefined && <span>Bahn {swim.l}</span>}
        </div>
      </div>
      <div className="share-start__times">
        {swim.q && <strong className="share-start__status">{swim.q}</strong>}
        {swim.st !== undefined && <strong aria-label={`Ergebnis ${formatShareSwimTime(swim.st)}`}>{formatShareSwimTime(swim.st)}</strong>}
        {swim.p !== undefined && <small>Platz {swim.p}</small>}
        {swim.et !== undefined && <small>Meldezeit <b>{formatShareSwimTime(swim.et)}</b></small>}
      </div>
    </li>
  );
}

function ShareSnapshot({ fragment }: { fragment: string }) {
  const [payload, setPayload] = useState<SharePayloadV1 | null | undefined>(undefined);
  const [copyState, setCopyState] = useState<"idle" | "copied" | "failed">("idle");

  useEffect(() => {
    let active = true;
    void decodeSharePayload(fragment).then(
      (value) => { if (active) setPayload(value); },
      () => { if (active) setPayload(null); },
    );
    return () => { active = false; };
  }, [fragment]);

  async function copyLink() {
    try {
      await navigator.clipboard.writeText(window.location.href);
      setCopyState("copied");
    } catch {
      setCopyState("failed");
    }
  }

  if (payload === undefined) return <p role="status">Starts werden geladen …</p>;
  if (payload === null) return (
    <section className="share-card">
      <h1>Starts nicht verfügbar</h1>
      <p>Der Link fehlt oder ist ungültig. Bitte öffne den vollständigen geteilten Link.</p>
      <a className="share-action" href="/">Zur Startseite</a>
    </section>
  );

  const days = groupStarts(payload.e);
  const hasCalendar = upcomingCalendarStarts(payload).length > 0;
  return (
    <>
      <header className="share-identity">
        <p>{payload.m}</p>
        <h1>{payload.s}</h1>
        <div className="share-facts">
          {payload.c && <span>{payload.c}</span>}
          {payload.y !== undefined && <span>Jahrgang {payload.y}</span>}
        </div>
      </header>
      <section aria-labelledby="share-starts">
        <div className="share-heading">
          <h2 id="share-starts">Starts</h2>
          {hasCalendar && <button className="share-action" onClick={() => downloadCalendar(payload)}>Termine in Kalender (.ics)</button>}
        </div>
        {days.size === 0 && <p>Keine Starts im geteilten Link.</p>}
        {[...days].map(([day, swims]) => (
          <section className="share-card share-day" key={day}>
            <h3><time dateTime={day}>{formatDay(day)} {day.slice(0, 4)}</time></h3>
            <ul>{swims.map((swim, index) => <StartRow key={index} swim={swim} />)}</ul>
          </section>
        ))}
      </section>
      <section className="share-card" aria-labelledby="share-open">
        <h2 id="share-open">Live mit SwimResults</h2>
        <p>Live-Ergebnisse und Benachrichtigungen direkt auf deinem Gerät. Kopiere den Link, um ihn nach der Installation in der App zu öffnen.</p>
        <div className="share-actions">
          <a className="share-action share-action--primary" href={`swimresults://s${fragment}`}>In SwimResults öffnen</a>
          <button className="share-action" onClick={() => void copyLink()}>Link kopieren</button>
          <span role="status">{copyState === "copied" ? "Kopiert" : copyState === "failed" ? "Bitte kopiere den Link aus der Adressleiste." : ""}</span>
        </div>
      </section>
    </>
  );
}

export function SharePage() {
  const [fragment, setFragment] = useState(() => window.location.hash);
  useEffect(() => {
    const onHashChange = () => setFragment(window.location.hash);
    window.addEventListener("hashchange", onHashChange);
    return () => window.removeEventListener("hashchange", onHashChange);
  }, []);
  return (
    <main className="share-page">
      <div className="share-toolbar"><strong>SwimResults</strong><ThemeToggle /></div>
      <ShareSnapshot key={fragment} fragment={fragment} />
    </main>
  );
}
