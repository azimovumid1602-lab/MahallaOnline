import { useEffect, useRef } from "react";
import type { Status } from "@/lib/constants";
import { STATUS_META } from "@/lib/constants";

export type MapProblem = { id: string; lat: number; lng: number; title: string; status: Status };

const COLORS: Record<Status, string> = {
  yuborildi: "#6b7280",
  korib_chiqilmoqda: "#d4a017",
  jarayonda: "#2563eb",
  hal_qilindi: "#16a34a",
};
const esc = (s: string) => s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);
const DEFAULT_CENTER: [number, number] = [41.3111, 69.2797];

/** Muammolarni xaritada ko'rsatadi. Bitta nuqta bo'lsa — yaqinlashtiriladi. */
export function ProblemMap({ problems, lang = "uz", height = "h-80" }: { problems: MapProblem[]; lang?: "uz" | "ru"; height?: string }) {
  const el = useRef<HTMLDivElement>(null);

  useEffect(() => {
    let dead = false;
    let map: any;
    (async () => {
      const L = (await import("leaflet")).default;
      await import("leaflet/dist/leaflet.css");
      if (dead || !el.current) return;
      map = L.map(el.current, { scrollWheelZoom: false }).setView(DEFAULT_CENTER, 12);
      L.tileLayer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png", { maxZoom: 19, attribution: "&copy; OpenStreetMap" }).addTo(map);
      const pts: [number, number][] = [];
      for (const p of problems) {
        pts.push([p.lat, p.lng]);
        L.circleMarker([p.lat, p.lng], { radius: 10, color: "#fff", weight: 2, fillColor: COLORS[p.status], fillOpacity: 1 })
          .addTo(map)
          .bindPopup(
            `<strong>${esc(p.title)}</strong><br>${esc(STATUS_META[p.status][lang])}<br><a href="/muammolar/${encodeURIComponent(p.id)}">${lang === "uz" ? "Batafsil" : "Подробнее"} →</a>`,
          );
      }
      if (pts.length === 1) map.setView(pts[0], 17);
      else if (pts.length > 1) map.fitBounds(pts, { padding: [30, 30], maxZoom: 17 });
    })();
    return () => {
      dead = true;
      map?.remove();
    };
  }, [problems, lang]);

  return <div ref={el} className={`isolate z-0 w-full overflow-hidden rounded-2xl border-2 bg-secondary ${height}`} />;
}
