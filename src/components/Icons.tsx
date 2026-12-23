// 24px icons drawn for this site. All decorative: the control that holds one carries the name.
import type { JSX } from "@solidjs/web";

const Icon = (props: { d: string; size?: number; children?: JSX.Element }) => (
  <svg
    width={props.size ?? 24}
    height={props.size ?? 24}
    viewBox="0 0 24 24"
    fill="currentColor"
    aria-hidden="true"
  >
    <path d={props.d} />
    {props.children}
  </svg>
);

export const PlaylistIcon = () => <Icon d="M3 5h17v2H3zm0 5h12v2H3zm0 5h8v2H3zm12-2 7 4-7 4z" />;
export const MenuIcon = () => <Icon d="M3 6h18v1.5H3zm0 5.25h18v1.5H3zm0 5.25h18V18H3z" />;
export const HomeIcon = () => (
  <Icon d="M12 3 3 10.5V21h6.5v-6h5v6H21V10.5zm7.5 16.5h-3.5v-6h-8v6H4.5v-8.3L12 5l7.5 6.2z" />
);
export const HomeFilledIcon = () => <Icon d="M12 3 3 10.5V21h6.5v-6h5v6H21V10.5z" />;
export const ShuffleIcon = () => (
  <Icon d="M16.8 4.2 20 7.4l-3.2 3.2-1.06-1.06 1.4-1.39h-1.42c-1.7 0-2.86.95-3.88 2.36l-.92-1.1C12.14 7.82 13.6 6.65 15.72 6.65h1.42l-1.4-1.39zM3 6.65h2.28c2.5 0 3.84 1.62 5.02 3.4l1.2 1.83c1.06 1.6 2.12 2.97 4.2 2.97h1.44l-1.4-1.4 1.06-1.05L20 15.6l-3.2 3.2-1.06-1.06 1.4-1.39h-1.44c-2.9 0-4.32-1.95-5.43-3.65l-1.2-1.83C8 9.1 7.1 8.15 5.28 8.15H3zm0 9.2h2.28c1.25 0 2.05-.46 2.74-1.18l.95 1.13c-.92.94-2.07 1.55-3.69 1.55H3z" />
);
export const CodeIcon = () => (
  <Icon d="m8.6 6.5 1.06 1.06L5.2 12l4.46 4.44-1.06 1.06L3.1 12zm6.8 0L20.9 12l-5.5 5.5-1.06-1.06L18.8 12l-4.46-4.44z" />
);
export const PlusIcon = () => <Icon d="M11.25 4h1.5v7.25H20v1.5h-7.25V20h-1.5v-7.25H4v-1.5h7.25z" />;
export const CloseIcon = () => (
  <Icon d="m6.06 5 5.94 5.94L17.94 5 19 6.06 13.06 12 19 17.94 17.94 19 12 13.06 6.06 19 5 17.94 10.94 12 5 6.06z" />
);
export const SearchIcon = (props: { size?: number }) => (
  <Icon
    size={props.size}
    d="M10 3.5a6.5 6.5 0 0 1 5.16 10.45l5.2 5.2-1.06 1.06-5.2-5.2A6.5 6.5 0 1 1 10 3.5zm0 1.5a5 5 0 1 0 0 10 5 5 0 0 0 0-10z"
  />
);
export const ShareIcon = () => (
  <Icon d="M14 4.5 21 11l-7 6.5v-4c-4.6 0-7.8 1.5-10 5 .9-4.9 3.7-9.3 10-10.2zm1.5 3.4v1.9l-1.3.18C10.4 10.5 8.1 12 6.7 14.5c2-1.1 4.4-1.5 7.3-1.5h1.5v1.1L18.8 11z" />
);
export const ExternalIcon = () => (
  <Icon size={14} d="M13 4h7v7h-1.5V6.56l-7.47 7.47-1.06-1.06 7.47-7.47H13zM5 6h6v1.5H6.5v10h10V13H18v6H5z" />
);
export const CopyIcon = () => (
  <Icon size={20} d="M8 3h11v13h-1.5V4.5H8zM4.5 7H16v14H4.5zM6 8.5v11h8.5v-11z" />
);
export const CheckIcon = () => <Icon size={20} d="m9.5 16.2-4.2-4.2-1.06 1.06L9.5 18.3 20 7.8l-1.06-1.06z" />;
export const PlayIcon = () => <Icon d="M7 4.5v15L19.5 12z" />;
export const PauseIcon = () => <Icon d="M6.5 4.5h4v15h-4zm7 0h4v15h-4z" />;
export const NextIcon = () => <Icon d="M5 5v14l10-7zm11 0h2.5v14H16z" />;
// Material "settings" glyph (Apache License 2.0).
export const GearIcon = () => (
  <Icon d="M19.14 12.94c.04-.3.06-.61.06-.94 0-.32-.02-.64-.07-.94l2.03-1.58a.49.49 0 0 0 .12-.61l-1.92-3.32a.49.49 0 0 0-.59-.22l-2.39.96c-.5-.38-1.03-.7-1.62-.94l-.36-2.54a.48.48 0 0 0-.48-.41h-3.84c-.24 0-.43.17-.47.41l-.36 2.54c-.59.24-1.13.57-1.62.94l-2.39-.96a.49.49 0 0 0-.59.22L2.74 8.87a.48.48 0 0 0 .12.61l2.03 1.58c-.05.3-.09.63-.09.94s.02.64.07.94l-2.03 1.58a.49.49 0 0 0-.12.61l1.92 3.32c.12.22.37.29.59.22l2.39-.96c.5.38 1.03.7 1.62.94l.36 2.54c.05.24.24.41.48.41h3.84c.24 0 .44-.17.47-.41l.36-2.54c.59-.24 1.13-.56 1.62-.94l2.39.96c.22.08.47 0 .59-.22l1.92-3.32a.48.48 0 0 0-.12-.61zM12 15.6a3.6 3.6 0 1 1 0-7.2 3.6 3.6 0 0 1 0 7.2z" />
);
export const BackIcon = () => (
  <Icon d="M21 11.25H6.31l5.47-5.47-1.06-1.06L3.44 12l7.28 7.28 1.06-1.06-5.47-5.47H21z" />
);
export const TheaterIcon = () => <Icon d="M2.5 6h19v12h-19zM4 7.5v9h16v-9z" />;
export const DefaultViewIcon = () => <Icon d="M4 6h16v12H4zm1.5 1.5v9h13v-9z" />;
export const FullscreenIcon = () => (
  <Icon d="M4 4h6v1.5H5.5V10H4zm10 0h6v6h-1.5V5.5H14zM4 14h1.5v4.5H10V20H4zm14.5 0H20v6h-6v-1.5h4.5z" />
);
export const ExitFullscreenIcon = () => (
  <Icon d="M8.5 4H10v6H4V8.5h4.5zm7 0H17v4.5h4.5V10H15.5zM4 14h6v6H8.5v-4.5H4zm11.5 0h6v1.5H17V20h-1.5z" />
);
export const GitHubIcon = () => (
  <svg width="24" height="24" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">
    <path d="M8 0a8 8 0 0 0-2.53 15.59c.4.07.55-.17.55-.38v-1.35c-2.23.48-2.7-1.07-2.7-1.07-.36-.93-.89-1.17-.89-1.17-.73-.5.05-.49.05-.49.8.06 1.23.83 1.23.83.72 1.22 1.88.87 2.33.66.07-.52.28-.87.5-1.07-1.78-.2-3.65-.89-3.65-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82a7.6 7.6 0 0 1 4 0c1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.28.82 2.15 0 3.07-1.87 3.75-3.66 3.95.29.25.54.73.54 1.48v2.2c0 .21.15.46.55.38A8 8 0 0 0 8 0Z" />
  </svg>
);
export const Mark = () => (
  <img src={`${import.meta.env.BASE_URL}monkey-mark.svg`} width="32" height="32" alt="" />
);
export const GamepadIcon = () => (
  <Icon d="M7.5 6h9A5.5 5.5 0 0 1 22 11.5c0 3.5-.6 6.5-2.6 6.5-1.7 0-2.4-2.5-4-2.5H8.6c-1.6 0-2.3 2.5-4 2.5C2.600 18 2 15 2 11.500A5.500 5.500 0 0 1 7.500 6zM7 8.500V10.200H5.300v1.600H7v1.700h1.600v-1.700h1.700v-1.600H8.600V8.500zm8.300 2.800a1.100 1.100 0 1 0 0 2.200 1.100 1.100 0 0 0 0-2.200zm2-2.800a1.100 1.100 0 1 0 0 2.200 1.100 1.100 0 0 0 0-2.200z" />
);
export const BookmarkIcon = () => <Icon d="M6 3h12v18l-6-4.2L6 21zm1.5 1.5v13.6l4.5-3.15 4.5 3.15V4.5z" />;
export const BookmarkFilledIcon = () => <Icon d="M6 3h12v18l-6-4.2L6 21z" />;
export const MoreIcon = () => (
  <Icon d="M5 10.25a1.75 1.75 0 1 1 0 3.5 1.75 1.75 0 0 1 0-3.5zm7 0a1.75 1.75 0 1 1 0 3.5 1.75 1.75 0 0 1 0-3.5zm7 0a1.75 1.75 0 1 1 0 3.5 1.75 1.75 0 0 1 0-3.5z" />
);
export const CaptionsIcon = () => (
  <Icon d="M3 5h18v14H3zm1.5 1.5v11h15v-11zM6 9.5h5V11H7.5v2H11v1.5H6zm7 0h5V11h-3.5v2H18v1.5h-5z" />
);
export const LinkIcon = () => (
  <Icon d="M10.6 13.4a3.5 3.5 0 0 1 0-4.95l3-3a3.5 3.5 0 0 1 4.95 4.95l-1.4 1.4-1.06-1.06 1.4-1.4a2 2 0 0 0-2.83-2.83l-3 3a2 2 0 0 0 0 2.83zm2.8-2.8a3.5 3.5 0 0 1 0 4.95l-3 3a3.5 3.5 0 0 1-4.95-4.95l1.4-1.4 1.06 1.06-1.4 1.4a2 2 0 0 0 2.83 2.83l3-3a2 2 0 0 0 0-2.83z" />
);
