import React from "react";
import ReactDOM from "react-dom/client";
import "./fonts.css";
import "./styles.css";
import Portal from "./portal/Portal";
import { ThemeProvider } from "./portal/Theme";
import "./portal/night.css";
import "./ui/design-tokens.css";
import "./ui/refinement.css";
import "./ui/workspace-polish.css";
import "./portal/portal-page-polish.css";
import "./ui/operational-polish.css";
import "./portal/landing-design.css";
import { Skeleton } from "./ui/Skeleton";

const Demo = React.lazy(() => import("./demo/Demo"));
const Console = React.lazy(() => import("./App"));
const DroneExplodeBackdrop = React.lazy(() => import("./DroneExplodeBackdrop"));
const path = location.pathname;

ReactDOM.createRoot(document.getElementById("root")!).render(
  <React.StrictMode>
    <ThemeProvider>
      {(path === "/demo" || path === "/console") && (
        <React.Suspense fallback={null}>
          <DroneExplodeBackdrop />
        </React.Suspense>
      )}
      {path === "/demo" ? (
        <React.Suspense
          fallback={<Skeleton label="正在准备 AERIS 演示场景…" />}
        >
          <Demo />
        </React.Suspense>
      ) : path === "/console" ? (
        <React.Suspense fallback={<Skeleton label="正在准备深圳三维大厅…" />}>
          <Console initialMapKind="shenzhen" />
        </React.Suspense>
      ) : (
        <Portal />
      )}
    </ThemeProvider>
  </React.StrictMode>,
);
