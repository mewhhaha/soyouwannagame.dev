import "@fontsource-variable/roboto";
import "@fontsource-variable/geist-mono";
import "./styles.css";
import { HydrationScript, type JSX } from "@solidjs/web";

export default function Document(props: { children?: JSX.Element }) {
  return (
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="color-scheme" content="light dark" />
        <meta name="theme-color" media="(prefers-color-scheme: light)" content="#ffffff" />
        <meta name="theme-color" media="(prefers-color-scheme: dark)" content="#000000" />
        <meta property="og:type" content="website" />
        <link rel="icon" href="/monkey-rgb.svg" type="image/svg+xml" />
        <HydrationScript />
      </head>
      <body>
        <div id="app">{props.children}</div>
        <noscript>This site draws its demos with JavaScript, so it needs JavaScript turned on.</noscript>
      </body>
    </html>
  );
}
