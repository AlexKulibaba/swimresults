import { useState } from "react";
import type { Meet, MeetClock } from "../meet";
import { formatDay } from "./format";

/** Starting a replay: the first day of the meet at the first session's start. */
export function replayStart(meet: Meet): MeetClock {
  const first = [...meet.sessions].sort((a, b) => `${a.date}${a.daytime}`.localeCompare(`${b.date}${b.daytime}`))[0];
  return `${first?.date ?? meet.summary.firstDay}T${first?.daytime ?? "08:00"}`;
}

function shiftClock(clock: MeetClock, deltaMinutes: number): MeetClock {
  const match = clock.match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$/);
  if (!match) return clock;
  const [, y, m, d, hh, mm] = match;
  const ms = Date.UTC(Number(y), Number(m) - 1, Number(d), Number(hh), Number(mm)) + deltaMinutes * 60_000;
  const next = new Date(ms);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${next.getUTCFullYear()}-${pad(next.getUTCMonth() + 1)}-${pad(next.getUTCDate())}T${pad(next.getUTCHours())}:${pad(next.getUTCMinutes())}`;
}

interface DockProps {
  meet: Meet;
  replay: MeetClock | null;
  onStart: () => void;
  onChange: (replay: MeetClock) => void;
  onEnd: () => void;
}

/**
 * Compact floating bottom-left replay menu, available on every screen.
 * When active, stays amber-accented with the active replay timestamp so it is never mistaken for live data.
 */
export function ReplayDock({ meet, replay, onStart, onChange, onEnd }: DockProps) {
  const [open, setOpen] = useState(false);
  const days = [...new Set(meet.sessions.map((session) => session.date))].sort();

  if (!replay) {
    return (
      <div className="replay-dock" aria-label="Wiederholung">
        <button
          type="button"
          className="replay-dock__pill"
          onClick={() => {
            onStart();
            setOpen(true);
          }}
        >
          <span aria-hidden="true">↺</span>
          <span>Wiederholung</span>
        </button>
      </div>
    );
  }

  const [date, time] = replay.split("T") as [string, string];

  return (
    <div className="replay-dock" aria-label="Wiederholung">
      {open && (
        <div className="replay-dock__panel" role="dialog" aria-label="Wiederholungszeit einstellen">
          <div className="replay-dock__panel-head">
            <strong>Wiederholung</strong>
            <button
              type="button"
              className="replay-dock__close"
              onClick={() => setOpen(false)}
              aria-label="Menü einklappen"
            >
              ×
            </button>
          </div>
          <p className="replay-dock__note">Zeigt nur, was zu dieser Zeit bekannt war. Keine Live-Daten.</p>
          <div className="replay-dock__fields">
            <label>
              <span className="visually-hidden">Tag</span>
              <select value={date} onChange={(event) => onChange(`${event.target.value}T${time}`)}>
                {days.map((day) => (
                  <option key={day} value={day}>
                    {formatDay(day)}
                  </option>
                ))}
              </select>
            </label>
            <label>
              <span className="visually-hidden">Uhrzeit</span>
              <input
                type="time"
                value={time}
                onChange={(event) => event.target.value && onChange(`${date}T${event.target.value}`)}
              />
            </label>
          </div>
          <div className="replay-dock__steps">
            <button type="button" className="replay-dock__step num" onClick={() => onChange(shiftClock(replay, -15))}>
              −15m
            </button>
            <button type="button" className="replay-dock__step num" onClick={() => onChange(shiftClock(replay, 15))}>
              +15m
            </button>
            <button type="button" className="replay-dock__step num" onClick={() => onChange(shiftClock(replay, 60))}>
              +1h
            </button>
            <button
              type="button"
              className="replay-dock__end"
              onClick={() => {
                setOpen(false);
                onEnd();
              }}
            >
              Echtzeit
            </button>
          </div>
        </div>
      )}

      <button
        type="button"
        className="replay-dock__pill replay-dock__pill--active"
        aria-expanded={open}
        onClick={() => setOpen((value) => !value)}
      >
        <span className="replay-dock__dot" aria-hidden="true" />
        <span className="replay-dock__label">Wiederholung</span>
        <span className="replay-dock__time mono">
          {formatDay(date)} · {time}
        </span>
      </button>
    </div>
  );
}
