export const sources = import.meta.glob<string>(
  [
    "../demos/*.goose",
    "!../demos/stage.goose",
    "!../demos/kit.goose",
    "!../demos/diorama.goose",
    "!../demos/sparring.goose",
    "!../demos/brook.goose",
  ],
  {
    query: "?raw",
    import: "default",
  },
);
