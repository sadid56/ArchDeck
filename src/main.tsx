import { createRoot } from "react-dom/client";
import { HashRouter } from "react-router-dom";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import App from "@/App";
import "./index.css";

window.addEventListener("keydown", (e) => {
  if (e.key === "Tab") document.body.classList.add("using-keyboard");
});
window.addEventListener("pointerdown", () => {
  document.body.classList.remove("using-keyboard");
});
const client = new QueryClient({
  defaultOptions: {
    queries: { retry: false, staleTime: 60000, refetchOnWindowFocus: true },
  },
});
createRoot(document.getElementById("root")!).render(
  <QueryClientProvider client={client}>
    <HashRouter>
      <App />
    </HashRouter>
  </QueryClientProvider>,
);
