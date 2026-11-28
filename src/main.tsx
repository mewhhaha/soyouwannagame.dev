import "@fontsource-variable/roboto";
import "@fontsource-variable/geist-mono";
import "./styles.css";
import { render } from "@solidjs/web";
import { RouterProvider } from "@tanstack/solid-router";
import { router } from "./router";

render(() => <RouterProvider router={router} />, document.getElementById("app")!);
