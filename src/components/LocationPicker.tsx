import { useEffect, useRef } from "react";

export type LatLng = { lat: number; lng: number };
const DEFAULT_CENTER: [number, number] = [41.3111, 69.2797]; // Toshkent

/** Xaritada bosib joy belgilash (OpenStreetMap + Leaflet, kalit kerak emas). */
export function LocationPicker({ value, onChange }: { value: LatLng | null; onChange: (v: LatLng) => void }) {
  const el = useRef<HTMLDivElement>(null);
  const map = useRef<any>(null);
  const marker = useRef<any>(null);
  const lib = useRef<any>(null);
  const cb = useRef(onChange);
  cb.current = onChange;

  useEffect(() => {
    let dead = false;
    (async () => {
      const L = (await import("leaflet")).default;
      await import("leaflet/dist/leaflet.css");
      if (dead || !el.current) return;
      lib.current = L;
      const m = L.map(el.current, { scrollWheelZoom: false }).setView(
        value ? [value.lat, value.lng] : DEFAULT_CENTER,
        value ? 17 : 12,
      );
      L.tileLayer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png", {
        maxZoom: 19,
        attribution: "&copy; OpenStreetMap",
      }).addTo(m);
      m.on("click", (e: any) => cb.current({ lat: e.latlng.lat, lng: e.latlng.lng }));
      map.current = m;
      if (value) place(value);
    })();
    return () => {
      dead = true;
      map.current?.remove();
      map.current = null;
      marker.current = null;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  function place(v: LatLng) {
    const L = lib.current;
    if (!L || !map.current) return;
    if (!marker.current) {
      marker.current = L.marker([v.lat, v.lng], {
        icon: L.divIcon({ className: "", html: '<div style="font-size:34px;line-height:1;transform:translate(-50%,-100%)">📍</div>', iconSize: [0, 0] }),
      }).addTo(map.current);
    } else marker.current.setLatLng([v.lat, v.lng]);
    map.current.setView([v.lat, v.lng], Math.max(map.current.getZoom(), 17));
  }

  useEffect(() => {
    if (value) place(value);
  }, [value?.lat, value?.lng]); // eslint-disable-line react-hooks/exhaustive-deps

  return <div ref={el} className="isolate z-0 h-64 w-full overflow-hidden rounded-xl border-2 bg-secondary" />;
}
