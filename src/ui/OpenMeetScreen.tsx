import { useEffect, useState, type DragEvent } from "react";
import {
  fetchLiveCompetitionBytes,
  fetchLiveCompetitions,
  type LiveCompetitionSummary,
} from "../live/client";
import type { OpenMeetError, OpenMeetResult } from "../meet";

const errorMessages: Record<OpenMeetError, string> = {
  "not-a-lenex-meet":
    "Diese Datei konnte nicht als Wettkampf gelesen werden. Bitte wähle eine LENEX-Datei (.lxf, .lef) oder eine World-Aquatics-JSON-Datei.",
};

interface Props {
  /** Opens the file and keeps it on the device if it is a meet. */
  onOpen: (bytes: Uint8Array) => Promise<OpenMeetResult>;
}

/** Start screen: the meet file is read in the browser only and never uploaded (ADR 0001). */
export function OpenMeetScreen({ onOpen }: Props) {
  const [error, setError] = useState<string | null>(null);
  const [dragging, setDragging] = useState(false);

  async function open(bytes: Uint8Array) {
    const result = await onOpen(bytes);
    if (!result.ok) setError(errorMessages[result.error]);
  }

  async function openFile(file: File | undefined) {
    if (file) await open(new Uint8Array(await file.arrayBuffer()));
  }

  function onDrop(event: DragEvent) {
    event.preventDefault();
    setDragging(false);
    void openFile(event.dataTransfer.files[0]);
  }

  return (
    <section className="stack">
      <h1>Wettkampf öffnen</h1>
      <label
        className={`dropzone${dragging ? " dropzone--active" : ""}`}
        onDragOver={(event) => {
          event.preventDefault();
          setDragging(true);
        }}
        onDragLeave={() => setDragging(false)}
        onDrop={onDrop}
      >
        <span className="dropzone__title">Wettkampf-Datei wählen</span>
        <span className="muted">.lxf, .lef oder World-Aquatics .json – oder hierher ziehen</span>
        <input
          type="file"
          accept=".lxf,.lef,.json"
          className="visually-hidden"
          onChange={(event) => void openFile(event.target.files?.[0])}
        />
      </label>
      {error && (
        <p className="error" role="alert">
          {error}
        </p>
      )}
      <p className="muted">
        Lokale Dateien werden nur in deinem Browser gelesen und auf diesem Gerät gespeichert – nirgendwohin hochgeladen.
      </p>
      <LiveWorldAquaticsPicker onLoaded={(bytes) => void open(bytes)} />
      {import.meta.env.DEV && <DevSamples onLoaded={(bytes) => void open(bytes)} />}
    </section>
  );
}

/** Live World Aquatics competition browser backed by `/api/world-aquatics/...`. */
function LiveWorldAquaticsPicker({ onLoaded }: { onLoaded: (bytes: Uint8Array) => void }) {
  const [competitions, setCompetitions] = useState<LiveCompetitionSummary[]>([]);
  const [loadingId, setLoadingId] = useState<number | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [expanded, setExpanded] = useState(false);

  useEffect(() => {
    fetchLiveCompetitions()
      .then(setCompetitions)
      .catch(() => setCompetitions([]));
  }, []);

  async function openCompetition(id: number) {
    setLoadingId(id);
    setError(null);
    try {
      const snap = await fetchLiveCompetitionBytes(id);
      if (snap.bytes.length > 0) onLoaded(snap.bytes);
    } catch {
      setError("Wettkampf konnte nicht geladen werden.");
    } finally {
      setLoadingId(null);
    }
  }

  if (competitions.length === 0) return null;

  const visible = expanded ? competitions : competitions.slice(0, 6);

  return (
    <section className="live-picker" aria-label="World Aquatics Live-Wettkämpfe">
      <div className="live-picker__head">
        <h2 className="section-heading">World Aquatics (Live)</h2>
        {competitions.length > 6 && (
          <button type="button" className="btn-inline" onClick={() => setExpanded((v) => !v)}>
            {expanded ? "Weniger" : `Alle ${competitions.length}`}
          </button>
        )}
      </div>
      <ul className="live-picker__list">
        {visible.map((comp) => (
          <li key={comp.id} className="live-picker__item">
            <button
              type="button"
              className="live-picker__btn"
              disabled={loadingId !== null}
              onClick={() => void openCompetition(comp.id)}
            >
              <span className="live-picker__info">
                <span className="live-picker__name">{comp.name}</span>
                <span className="live-picker__meta mono">
                  {comp.city}
                  {comp.country ? ` (${comp.country})` : ""} · {comp.dateFrom}
                </span>
              </span>
              <span className="live-picker__right">
                {loadingId === comp.id ? (
                  <span className="live-picker__badge">Lädt …</span>
                ) : comp.status === "live" ? (
                  <span className="live-picker__badge live-picker__badge--live">
                    <span className="live-dot" aria-hidden="true" />
                    Live
                  </span>
                ) : comp.status === "upcoming" ? (
                  <span className="live-picker__badge">Bald</span>
                ) : (
                  <span className="live-picker__badge">Ergebnisse</span>
                )}
              </span>
            </button>
          </li>
        ))}
      </ul>
      {error && (
        <p className="error" role="alert">
          {error}
        </p>
      )}
    </section>
  );
}

/** Development only: one-click loading of local files in `samples/`. */
function DevSamples({ onLoaded }: { onLoaded: (bytes: Uint8Array) => void }) {
  const [files, setFiles] = useState<string[]>([]);

  useEffect(() => {
    fetch("/__samples/")
      .then((response) => response.json())
      .then(setFiles)
      .catch(() => setFiles([]));
  }, []);

  async function load(file: string) {
    const response = await fetch(`/__samples/${encodeURIComponent(file)}`);
    onLoaded(new Uint8Array(await response.arrayBuffer()));
  }

  if (files.length === 0) return null;

  return (
    <section className="dev-samples">
      <h2>Beispieldateien (nur Entwicklung)</h2>
      <ul>
        {files.map((file) => (
          <li key={file}>
            <button type="button" onClick={() => void load(file)}>
              {file}
            </button>
          </li>
        ))}
      </ul>
    </section>
  );
}
