export const sources = import.meta.glob<string>(
  [
    "../demos/*.goose",
    "!../demos/stage.goose",
    "!../demos/kit.goose",
    "!../demos/sideview.goose",
    "!../demos/pixelhero.goose",
    "!../demos/diorama.goose",
    "!../demos/sparring.goose",
    "!../demos/brook.goose",
    "!../demos/sunspire.goose",
    "!../demos/moonvale.goose",
  ],
  {
    query: "?raw",
    import: "default",
  },
);
