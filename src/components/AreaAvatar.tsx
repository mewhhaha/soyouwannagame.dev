import { critter } from "../engine/engine";
import type { AreaId } from "../data/terms";

// Each area is a "channel" with its own colour behind the critter.
const COLOUR: Record<AreaId, string> = {
  sprites: "#f59e0b",
  tiles: "#16a34a",
  shadows: "#4b5563",
  light: "#ca8a04",
  camera: "#2563eb",
  motion: "#db2777",
  collision: "#dc2626",
  look: "#7c3aed",
};
let url: string | undefined;
const critterUrl = () => (url ??= critter(0, "white").toDataURL());

export function AreaAvatar(props: { area: AreaId; size?: number }) {
  return (
    <span
      class="avatar"
      style={{ "--avatar": `${props.size ?? 36}px`, background: COLOUR[props.area] }}
      aria-hidden="true"
    >
      <img src={critterUrl()} alt="" width="12" height="12" />
    </span>
  );
}
