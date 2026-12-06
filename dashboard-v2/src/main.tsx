import { createRoot } from "react-dom/client";
import { App } from "./App";
import { needsKey } from "./server";
import "./styles.css";

createRoot(document.getElementById("root")!).render(
  needsKey ? <p className="keygate">Open the link with your key.</p> : <App />,
);
