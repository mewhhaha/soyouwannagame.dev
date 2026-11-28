import { demoOf, type Term } from "../data/terms";
import { DemoCanvas } from "./DemoCanvas";

export type ThumbnailProps = {
  term: Term;
  /** true while the card is hovered, focused, or (on touch screens) fully on screen */
  playing: boolean;
  /** show explanatory captions over the preview (the card's CC button) */
  captions: boolean;
  /** "large" for feed cards, "small" for up-next and other compact lists */
  size: "large" | "small";
};

/**
 * The picture for a word. Still, it's the word's thumbnail; while `playing`, it's the preview.
 * Fills its parent, which is a 16:9 box with `position: relative` and `overflow: hidden`.
 */
export function Thumbnail(props: ThumbnailProps) {
  return (
    <DemoCanvas
      demo={demoOf(props.term)}
      active={props.playing}
      transitionName={props.playing ? `demo-${props.term.id}` : undefined}
    />
  );
}
