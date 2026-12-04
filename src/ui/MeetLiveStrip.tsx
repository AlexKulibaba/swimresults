import { liveMeetSnapshot, type Meet, type MeetClock } from "../meet";
import { formatEventName } from "./format";

interface Props {
  meet: Meet;
  clock: MeetClock;
  onOpenEvent: (eventId: string) => void;
  onOpenHeat: (eventId: string, heatId: string) => void;
}

export function MeetLiveStrip({ meet, clock, onOpenEvent, onOpenHeat }: Props) {
  const { running, next } = liveMeetSnapshot(meet, clock);
  const current = running ?? next;
  if (!current) return null;

  const { event, heat, session } = current;
  const detail = running
    ? `Lauf ${running.heat.number}/${event.heats.length}`
    : event.daytime
      ? `${event.daytime} Uhr`
      : `Abschn. ${session.number}`;

  return (
    <button
      type="button"
      className={`live-strip${running ? " live-strip--running" : ""}`}
      onClick={() => (heat ? onOpenHeat(event.id, heat.id) : onOpenEvent(event.id))}
    >
      <span className={`live-strip__badge${running ? "" : " live-strip__badge--next"}`}>
        {running && <span className="live-strip__dot" aria-hidden="true" />}
        {running ? "Jetzt" : "Als Nächstes"}
      </span>
      <span className="live-strip__main">
        <span className="mono">WK {event.number}</span>
        <span className="live-strip__event">{formatEventName(event.name)}</span>
      </span>
      <span className="live-strip__heat num">{detail} →</span>
    </button>
  );
}
