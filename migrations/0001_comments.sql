CREATE TABLE sessions (
  token_hash TEXT PRIMARY KEY,
  github_id INTEGER NOT NULL,
  login TEXT NOT NULL,
  expires INTEGER NOT NULL
);
CREATE INDEX sessions_expiry ON sessions(expires);
CREATE TABLE comments (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  video TEXT NOT NULL,
  github_id INTEGER NOT NULL,
  login TEXT NOT NULL,
  body TEXT NOT NULL CHECK(length(body) BETWEEN 1 AND 2000),
  created INTEGER NOT NULL
);
CREATE INDEX comments_thread ON comments(video, id DESC);
CREATE INDEX comments_author_time ON comments(github_id, created DESC);
