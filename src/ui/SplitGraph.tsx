import { useMemo, useRef, useState } from "react";
import {
  comparableSwims,
  swimDetail,
  type Meet,
  type MeetClock,
  type SplitSegment,
  type SwimRef,
} from "../meet";
import { formatDifference, formatSwimTime, roundLabel } from "./format";

export type SplitGraphMode = "segment" | "cumulative" | "delta";

export interface GraphSeries {
  key: string;
  swimmerId: string;
  eventId: string;
  label: string;
  sublabel: string;
  swimTime: number;
  splits: SplitSegment[];
  color: string;
}

const seriesPalette = [
  "#2563eb", // blue
  "#f59e0b", // amber
  "#10b981", // emerald
  "#a855f7", // violet
  "#ef4444", // rose
  "#06b6d4", // cyan
  "#ec4899", // pink
  "#84cc16", // lime
];

export function seriesKey(ref: SwimRef): string {
  return `${ref.swimmerId}:${ref.eventId}`;
}

export function buildGraphSeries(meet: Meet, refs: SwimRef[], clock: MeetClock): GraphSeries[] {
  const result: GraphSeries[] = [];
  const seen = new Set<string>();

  for (const ref of refs) {
    const key = seriesKey(ref);
    if (seen.has(key)) continue;
    const detail = swimDetail(meet, ref.swimmerId, ref.eventId, clock);
    if (!detail || detail.swimTime === null || detail.splits.length < 2) continue;
    seen.add(key);
    result.push({
      key,
      swimmerId: detail.swimmer.id,
      eventId: ref.eventId,
      label: `${detail.swimmer.firstName} ${detail.swimmer.lastName}`,
      sublabel: `WK ${detail.eventNumber} · ${roundLabel(detail.round)}`,
      swimTime: detail.swimTime,
      splits: detail.splits,
      color: seriesPalette[result.length % seriesPalette.length]!,
    });
  }

  return result;
}

interface Props {
  meet: Meet;
  clock: MeetClock;
  /** Initial swims to plot; first swim also defines the stroke/distance pool for adding more swimmers. */
  initialRefs: SwimRef[];
  /** Optional preset swimmers from the same heat to offer as quick-toggle pills before searching the whole meet. */
  quickRefs?: { ref: SwimRef; label: string }[];
  onClose?: () => void;
}

const CHART_W = 560;
const CHART_H = 220;
const PAD = { top: 16, right: 16, bottom: 28, left: 54 };

export function SplitGraph({ meet, clock, initialRefs, quickRefs = [], onClose }: Props) {
  const [refs, setRefs] = useState<SwimRef[]>(initialRefs);
  const [mode, setMode] = useState<SplitGraphMode>("segment");
  const [selectedDist, setSelectedDist] = useState<number | null>(null);
  const [zoomRange, setZoomRange] = useState<[number, number] | null>(null);
  const [drag, setDrag] = useState<{ startX: number; currentX: number } | null>(null);
  const [pickerOpen, setPickerOpen] = useState(false);
  const [pickerQuery, setPickerQuery] = useState("");
  const svgRef = useRef<SVGSVGElement | null>(null);

  const series = useMemo(() => buildGraphSeries(meet, refs, clock), [meet, refs, clock]);
  const anchorRef = refs[0] ?? initialRefs[0];

  const allDistances = useMemo(() => {
    const set = new Set<number>();
    for (const s of series) {
      for (const sp of s.splits) set.add(sp.to);
    }
    return [...set].sort((a, b) => a - b);
  }, [series]);

  const distances = useMemo(() => {
    if (!zoomRange) return allDistances;
    const [from, to] = zoomRange;
    const subset = allDistances.filter((d) => d >= from && d <= to);
    return subset.length >= 2 ? subset : allDistances;
  }, [allDistances, zoomRange]);

  const isZoomed = zoomRange !== null && distances.length < allDistances.length;

  const activeDist =
    selectedDist !== null && distances.includes(selectedDist)
      ? selectedDist
      : (distances.at(-1) ?? null);

  const activeKeys = useMemo(() => new Set(refs.map(seriesKey)), [refs]);

  const addableSwims = useMemo(() => {
    if (!pickerOpen || !anchorRef) return [];
    return comparableSwims(meet, anchorRef, clock, pickerQuery)
      .filter((candidate) => !activeKeys.has(seriesKey({ swimmerId: candidate.swimmer.id, eventId: candidate.eventId })))
      .filter((candidate) => {
        const d = swimDetail(meet, candidate.swimmer.id, candidate.eventId, clock);
        return d !== null && d.splits.length >= 2;
      })
      .slice(0, 20);
  }, [pickerOpen, anchorRef, meet, clock, pickerQuery, activeKeys]);

  const toggleRef = (ref: SwimRef) => {
    const key = seriesKey(ref);
    setRefs((current) => {
      if (current.some((r) => seriesKey(r) === key)) {
        // Always keep at least one series on the chart.
        if (current.length <= 1) return current;
        return current.filter((r) => seriesKey(r) !== key);
      }
      return [...current, ref];
    });
  };

  const addRef = (ref: SwimRef) => {
    const key = seriesKey(ref);
    setRefs((current) => (current.some((r) => seriesKey(r) === key) ? current : [...current, ref]));
    setPickerQuery("");
  };

  // Compute chart scales strictly over the visible (zoomed) range.
  const plotW = CHART_W - PAD.left - PAD.right;
  const plotH = CHART_H - PAD.top - PAD.bottom;
  const minVisibleDist = distances[0] ?? 0;
  const maxVisibleDist = distances.at(-1) ?? 0;
  const totalDist = allDistances.at(-1) ?? 0;

  // Average finish time across plotted swimmers defines the constant-speed baseline for "delta" mode.
  const avgFinishTime =
    series.length > 0 ? series.reduce((sum, s) => sum + s.swimTime, 0) / series.length : 0;

  const valueOf = (sp: SplitSegment): number => {
    if (mode === "segment") return sp.segment;
    if (mode === "cumulative") return sp.cumulative;
    if (totalDist <= 0) return 0;
    return Math.round(sp.cumulative - avgFinishTime * (sp.to / totalDist));
  };

  const visibleValues = series.flatMap((s) =>
    s.splits
      .filter((sp) => sp.to >= minVisibleDist && sp.to <= maxVisibleDist)
      .map(valueOf),
  );
  const rawMin = visibleValues.length > 0 ? Math.min(...visibleValues) : 0;
  const rawMax = visibleValues.length > 0 ? Math.max(...visibleValues) : 100;
  const span = Math.max(rawMax - rawMin, mode === "delta" ? 40 : 50);
  const yMin =
    mode === "delta"
      ? Math.min(0, rawMin) - span * 0.14
      : mode === "cumulative" && !isZoomed
        ? 0
        : Math.max(0, rawMin - span * 0.14);
  const yMax = mode === "delta" ? Math.max(0, rawMax) + span * 0.14 : rawMax + span * 0.14;

  const xOf = (distance: number) => {
    if (distances.length <= 1 || maxVisibleDist === minVisibleDist) return PAD.left + plotW / 2;
    return PAD.left + ((distance - minVisibleDist) / (maxVisibleDist - minVisibleDist)) * plotW;
  };

  const yOf = (val: number) => {
    if (yMax === yMin) return PAD.top + plotH / 2;
    if (mode === "delta") {
      // In Differenz mode, faster/ahead (negative delta) plots ABOVE the 0 baseline so the leader is on top.
      return PAD.top + ((val - yMin) / (yMax - yMin)) * plotH;
    }
    // Higher time toward top, lower (faster) toward bottom.
    return PAD.top + plotH - ((val - yMin) / (yMax - yMin)) * plotH;
  };

  const clientXToSvgX = (clientX: number): number | null => {
    const svg = svgRef.current;
    if (!svg) return null;
    const rect = svg.getBoundingClientRect();
    if (rect.width === 0) return null;
    const raw = ((clientX - rect.left) / rect.width) * CHART_W;
    return Math.max(PAD.left, Math.min(CHART_W - PAD.right, raw));
  };

  const nearestDistance = (svgX: number): number | null => {
    if (distances.length === 0) return null;
    let best = distances[0]!;
    let bestDelta = Math.abs(xOf(best) - svgX);
    for (const d of distances) {
      const delta = Math.abs(xOf(d) - svgX);
      if (delta < bestDelta) {
        best = d;
        bestDelta = delta;
      }
    }
    return best;
  };

  const handlePointerDown = (event: React.PointerEvent<SVGSVGElement>) => {
    if (event.button !== 0) return;
    const x = clientXToSvgX(event.clientX);
    if (x === null) return;
    event.currentTarget.setPointerCapture(event.pointerId);
    setDrag({ startX: x, currentX: x });
  };

  const handlePointerMove = (event: React.PointerEvent<SVGSVGElement>) => {
    const x = clientXToSvgX(event.clientX);
    if (x === null) return;
    if (drag) {
      setDrag({ ...drag, currentX: x });
    } else {
      const nearest = nearestDistance(x);
      if (nearest !== null) setSelectedDist(nearest);
    }
  };

  const finishDrag = (event: React.PointerEvent<SVGSVGElement>) => {
    if (!drag) return;
    if (event.currentTarget.hasPointerCapture(event.pointerId)) {
      event.currentTarget.releasePointerCapture(event.pointerId);
    }
    const leftX = Math.min(drag.startX, drag.currentX);
    const rightX = Math.max(drag.startX, drag.currentX);
    const draggedEnough = rightX - leftX >= 10;
    setDrag(null);

    if (!draggedEnough) {
      const nearest = nearestDistance(drag.currentX);
      if (nearest !== null) setSelectedDist(nearest);
      return;
    }

    const inside = distances.filter((d) => {
      const px = xOf(d);
      return px >= leftX && px <= rightX;
    });

    if (inside.length >= 2) {
      setZoomRange([inside[0]!, inside.at(-1)!]);
    } else {
      const startD = nearestDistance(leftX);
      const endD = nearestDistance(rightX);
      if (startD !== null && endD !== null && startD !== endD) {
        setZoomRange([Math.min(startD, endD), Math.max(startD, endD)]);
      }
    }
  };

  const yTicks = [0, 0.25, 0.5, 0.75, 1].map((t) => Math.round(yMin + t * (yMax - yMin)));
  const formatYTick = (tick: number) => (mode === "delta" ? formatDifference(tick) : formatSwimTime(tick));

  // Inspection data at the active distance.
  const inspection = useMemo(() => {
    if (activeDist === null) return [];
    const rows = series
      .map((s) => {
        const split = s.splits.find((sp) => sp.to === activeDist);
        if (!split) return null;
        return { series: s, split, delta: totalDist > 0 ? Math.round(split.cumulative - avgFinishTime * (split.to / totalDist)) : 0 };
      })
      .filter((row): row is { series: GraphSeries; split: SplitSegment; delta: number } => row !== null)
      .sort((a, b) =>
        mode === "segment"
          ? a.split.segment - b.split.segment
          : a.split.cumulative - b.split.cumulative,
      );
    const best = rows[0] ? (mode === "segment" ? rows[0].split.segment : rows[0].split.cumulative) : null;
    return rows.map((row) => ({
      ...row,
      gap:
        best !== null
          ? (mode === "segment" ? row.split.segment : row.split.cumulative) - best
          : 0,
    }));
  }, [series, activeDist, mode, avgFinishTime, totalDist]);

  if (series.length === 0) {
    return (
      <section className="split-graph">
        <div className="split-graph__head">
          <strong>Split-Grafik</strong>
          {onClose && (
            <button type="button" className="split-graph__close" onClick={onClose} aria-label="Grafik schließen">
              ×
            </button>
          )}
        </div>
        <p className="muted">Für diesen Start sind keine Zwischenzeiten vorhanden.</p>
      </section>
    );
  }

  return (
    <section className="split-graph" aria-label="Split-Grafik">
      <div className="split-graph__head">
        <div className="split-graph__title-group">
          <strong className="split-graph__title">Split-Grafik</strong>
          <div className="sort-seg" role="group" aria-label="Darstellung">
            <button
              type="button"
              aria-pressed={mode === "segment"}
              className={`sort-seg__btn${mode === "segment" ? " sort-seg__btn--active" : ""}`}
              onClick={() => setMode("segment")}
            >
              Abschnitte
            </button>
            <button
              type="button"
              aria-pressed={mode === "cumulative"}
              className={`sort-seg__btn${mode === "cumulative" ? " sort-seg__btn--active" : ""}`}
              onClick={() => setMode("cumulative")}
            >
              Gesamtzeit
            </button>
            <button
              type="button"
              aria-pressed={mode === "delta"}
              className={`sort-seg__btn${mode === "delta" ? " sort-seg__btn--active" : ""}`}
              onClick={() => setMode("delta")}
            >
              Differenz
            </button>
          </div>
        </div>
        <div className="split-graph__head-actions">
          {isZoomed && (
            <button type="button" className="btn-inline btn-inline--accent" onClick={() => setZoomRange(null)}>
              Zoom {minVisibleDist}–{maxVisibleDist}m ×
            </button>
          )}
          <button
            type="button"
            className={`btn-inline${pickerOpen ? " btn-inline--accent" : ""}`}
            onClick={() => setPickerOpen((v) => !v)}
          >
            + Schwimmer
          </button>
          {onClose && (
            <button type="button" className="split-graph__close" onClick={onClose} aria-label="Grafik schließen">
              ×
            </button>
          )}
        </div>
      </div>

      {/* Active series chips */}
      <div className="split-graph__legend">
        {series.map((s) => (
          <button
            key={s.key}
            type="button"
            className="graph-chip graph-chip--active"
            style={{ "--chip-color": s.color } as React.CSSProperties}
            onClick={() => toggleRef({ swimmerId: s.swimmerId, eventId: s.eventId })}
            title={series.length > 1 ? `${s.label} entfernen` : s.label}
          >
            <span className="graph-chip__dot" aria-hidden="true" />
            <span className="graph-chip__name">{s.label}</span>
            <span className="graph-chip__time mono">{formatSwimTime(s.swimTime)}</span>
            {series.length > 1 && (
              <span className="graph-chip__rm" aria-hidden="true">
                ×
              </span>
            )}
          </button>
        ))}

        {/* Quick-toggle chips for other lanes in the same heat */}
        {quickRefs
          .filter((item) => !activeKeys.has(seriesKey(item.ref)))
          .map((item) => (
            <button
              key={seriesKey(item.ref)}
              type="button"
              className="graph-chip"
              onClick={() => addRef(item.ref)}
            >
              <span aria-hidden="true">+</span>
              <span>{item.label}</span>
            </button>
          ))}
      </div>

      {/* Add any swimmer from the same stroke/distance in the meet */}
      {pickerOpen && (
        <div className="split-graph__picker">
          <input
            type="search"
            className="split-graph__search"
            placeholder="Weiteren Schwimmer (gleiche Strecke) hinzufügen …"
            value={pickerQuery}
            onChange={(event) => setPickerQuery(event.target.value)}
            autoFocus
          />
          {addableSwims.length === 0 ? (
            <p className="split-graph__picker-empty muted">Keine weiteren Starts mit Zwischenzeiten gefunden.</p>
          ) : (
            <ul className="split-graph__picker-list">
              {addableSwims.map((candidate) => (
                <li key={seriesKey({ swimmerId: candidate.swimmer.id, eventId: candidate.eventId })}>
                  <button
                    type="button"
                    className="split-graph__picker-item"
                    onClick={() => addRef({ swimmerId: candidate.swimmer.id, eventId: candidate.eventId })}
                  >
                    <span className="split-graph__picker-name">
                      {candidate.swimmer.firstName} {candidate.swimmer.lastName}
                      <span className="split-graph__picker-sub">
                        WK {candidate.eventNumber} · {roundLabel(candidate.round)}
                      </span>
                    </span>
                    <span className="mono">{formatSwimTime(candidate.swimTime)}</span>
                  </button>
                </li>
              ))}
            </ul>
          )}
        </div>
      )}

      {/* SVG Line Chart */}
      <div className="split-graph__canvas">
        <svg
          ref={svgRef}
          viewBox={`0 0 ${CHART_W} ${CHART_H}`}
          className={`split-graph__svg${drag ? " split-graph__svg--dragging" : ""}`}
          role="img"
          aria-label={
            mode === "segment"
              ? "Abschnittszeiten pro Strecke"
              : mode === "cumulative"
                ? "Gesamtzeit pro Strecke"
                : "Zeitdifferenz relativ zur Durchschnittsgeschwindigkeit"
          }
          onPointerDown={handlePointerDown}
          onPointerMove={handlePointerMove}
          onPointerUp={finishDrag}
          onPointerCancel={() => setDrag(null)}
          onDoubleClick={() => setZoomRange(null)}
        >
          {/* Horizontal gridlines + Y labels */}
          {yTicks.map((tick, idx) => {
            const y = yOf(tick);
            return (
              <g key={idx}>
                <line
                  x1={PAD.left}
                  y1={y}
                  x2={CHART_W - PAD.right}
                  y2={y}
                  className="split-graph__grid"
                />
                <text x={PAD.left - 8} y={y + 3.5} textAnchor="end" className="split-graph__axis-text mono">
                  {formatYTick(tick)}
                </text>
              </g>
            );
          })}

          {/* Zero baseline (average speed) in Differenz mode */}
          {mode === "delta" && yMin <= 0 && yMax >= 0 && (
            <line
              x1={PAD.left}
              y1={yOf(0)}
              x2={CHART_W - PAD.right}
              y2={yOf(0)}
              className="split-graph__zero"
            />
          )}

          {/* Vertical distance guides + X labels */}
          {distances.map((dist) => {
            const x = xOf(dist);
            const isSelected = dist === activeDist;
            return (
              <g key={dist}>
                <line
                  x1={x}
                  y1={PAD.top}
                  x2={x}
                  y2={CHART_H - PAD.bottom}
                  className={isSelected ? "split-graph__cursor" : "split-graph__vgrid"}
                />
                <text
                  x={x}
                  y={CHART_H - 8}
                  textAnchor="middle"
                  className={`split-graph__axis-text mono${isSelected ? " split-graph__axis-text--active" : ""}`}
                >
                  {dist}m
                </text>
              </g>
            );
          })}

          {/* Active drag-to-zoom brush selection */}
          {drag && Math.abs(drag.currentX - drag.startX) >= 4 && (
            <rect
              x={Math.min(drag.startX, drag.currentX)}
              y={PAD.top}
              width={Math.abs(drag.currentX - drag.startX)}
              height={plotH}
              className="split-graph__brush"
            />
          )}

          {/* Series paths & points (clipped to visible zoomed distances) */}
          {series.map((s) => {
            const points = s.splits
              .filter((sp) => sp.to >= minVisibleDist && sp.to <= maxVisibleDist)
              .map((sp) => ({
                dist: sp.to,
                x: xOf(sp.to),
                y: yOf(valueOf(sp)),
              }));
            if (points.length === 0) return null;
            const d = points
              .map((pt, i) => `${i === 0 ? "M" : "L"} ${pt.x.toFixed(1)} ${pt.y.toFixed(1)}`)
              .join(" ");

            return (
              <g key={s.key}>
                <path d={d} fill="none" stroke={s.color} strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" />
                {points.map((pt) => (
                  <circle
                    key={pt.dist}
                    cx={pt.x}
                    cy={pt.y}
                    r={pt.dist === activeDist ? 5 : 3.4}
                    fill={s.color}
                    stroke="var(--surface)"
                    strokeWidth="1.8"
                  />
                ))}
              </g>
            );
          })}
        </svg>
        {allDistances.length >= 3 && !isZoomed && (
          <p className="split-graph__hint">Über die X-Achse ziehen zum Zoomen · Doppelklick zum Zurücksetzen</p>
        )}
      </div>

      {/* Distance telemetry readout */}
      {activeDist !== null && inspection.length > 0 && (
        <div className="split-graph__readout">
          <div className="split-graph__readout-head">
            <span className="mono">{activeDist} m</span>
            <span className="muted">
              {mode === "segment"
                ? "Abschnittszeit"
                : mode === "cumulative"
                  ? "Gesamtzeit"
                  : "vs. Ø-Tempo (oben = vorne)"}
            </span>
          </div>
          <ol className="split-graph__readout-list">
            {inspection.map(({ series: s, split, delta, gap }) => (
              <li key={s.key} className="split-graph__readout-row">
                <span className="split-graph__readout-who">
                  <span className="graph-chip__dot" style={{ background: s.color }} aria-hidden="true" />
                  <span>{s.label}</span>
                </span>
                <span className="split-graph__readout-vals mono">
                  {mode === "delta" ? (
                    <>
                      <strong className={delta < 0 ? "faster" : delta > 0 ? "slower" : ""}>
                        {formatDifference(delta)}
                      </strong>
                      <span className="muted">({formatSwimTime(split.cumulative)})</span>
                      {inspection.length > 1 && gap > 0 && (
                        <span className="slower">+{formatSwimTime(gap)}</span>
                      )}
                    </>
                  ) : (
                    <>
                      <strong>{formatSwimTime(mode === "segment" ? split.segment : split.cumulative)}</strong>
                      <span className="muted">
                        {mode === "segment"
                          ? `(${formatSwimTime(split.cumulative)})`
                          : `(${formatSwimTime(split.segment)})`}
                      </span>
                      {inspection.length > 1 && gap > 0 && (
                        <span className="slower">{formatDifference(gap)}</span>
                      )}
                    </>
                  )}
                </span>
              </li>
            ))}
          </ol>
        </div>
      )}
    </section>
  );
}
