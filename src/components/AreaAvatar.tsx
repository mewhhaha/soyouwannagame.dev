import { critter, type Pal } from "../engine/engine";
import type { AreaId } from "../data/terms";

// Each area is a "channel" with its own critter as the avatar.
const LOOK: Record<AreaId, Pal> = {
  sprites: "base",
  tiles: "moss",
  shadows: "shade",
  light: "base",
  camera: "sky",
  motion: "rose",
  collision: "rose",
  look: "moss",
};
const cache = new Map<string, string>();
function avatarUrl(pal: Pal) {
  let url = cache.get(pal);
  if (!url) cache.set(pal, (url = critter(0, pal).toDataURL()));
  return url;
}

export function AreaAvatar(props: { area: AreaId; size?: number }) {
  return (
    <span class="avatar" style={{ "--avatar": `${props.size ?? 36}px` }} aria-hidden="true">
      <img src={avatarUrl(LOOK[props.area])} alt="" width="12" height="12" />
    </span>
  );
}
