export const sourceFile = (id: string) => `src/demos/${id.replaceAll("-", "_")}.goose`;

export async function loadSource(id: string): Promise<string> {
  const { sources } = await import("./lessonSources");
  const load = sources[`../demos/${id.replaceAll("-", "_")}.goose`];
  if (!load) throw new Error(`No demo called ${id}`);
  return load();
}
