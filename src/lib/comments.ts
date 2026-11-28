export interface Comment {
  id: number;
  login: string;
  body: string;
  created: number;
}

export interface Thread {
  login: string | null;
  signInAvailable: boolean;
  comments: Comment[];
  more: boolean;
}

export interface CommentsLoadResult {
  thread: Thread | null;
  error: string;
}

export async function commentApi<T>(url: string, init?: RequestInit): Promise<T> {
  const response = await fetch(url, init);
  const data = (await response.json()) as T & { error?: string };
  if (!response.ok) throw new Error(data.error || "Couldn’t reach the comments service.");
  return data;
}

export async function fetchComments(video: string): Promise<CommentsLoadResult> {
  try {
    const thread = await commentApi<Thread>("/api/comments/" + encodeURIComponent(video));
    return { thread, error: "" };
  } catch (e) {
    return {
      thread: null,
      error: e instanceof Error ? e.message : "Couldn’t load comments. Try again.",
    };
  }
}

const dateFormatter = new Intl.DateTimeFormat("en-US", {
  year: "numeric",
  month: "short",
  day: "numeric",
  timeZone: "UTC",
});

export function formatCommentDate(createdSeconds: number): string {
  return dateFormatter.format(new Date(createdSeconds * 1000));
}
