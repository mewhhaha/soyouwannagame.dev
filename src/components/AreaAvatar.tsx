import type { AreaId } from "../data/terms";

export function AreaAvatar(props: { area: AreaId; size?: number }) {
  return (
    <img
      class="avatar"
      src={`${import.meta.env.BASE_URL}avatars/${props.area}.webp`}
      alt=""
      width={props.size ?? 36}
      height={props.size ?? 36}
    />
  );
}
