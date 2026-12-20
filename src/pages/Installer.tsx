import { getCurrentWebview } from "@tauri-apps/api/webview";
import { open } from "@tauri-apps/plugin-dialog";
import { FileUp } from "lucide-react";
import { useCallback, useEffect, useState } from "react";
import { Button } from "@/components/ui/Button";
import { Card } from "@/components/ui/Card";
import type { Review } from "@/types";
export function Installer({ review }: { review: Review }) {
  const [hover, setHover] = useState(false);

  const choose = useCallback(
    (id: string) => {
      review({
        action: "file",
        title: "Install this file?",
        package: { id },
        warning:
          "Only install trusted files. Only managed AppImages can be replaced. Archives have a 4 GiB extraction limit.",
      });
    },
    [review],
  );

  useEffect(() => {
    const subscription = getCurrentWebview().onDragDropEvent(({ payload }) => {
      setHover(payload.type === "over" || payload.type === "enter");
      if (payload.type === "drop" && payload.paths[0]) choose(payload.paths[0]);
    });
    return () => {
      void subscription.then((fn) => fn());
    };
  }, [choose]);

  return (
    <Card
      className={
        "flex flex-col gap-5 items-center justify-center h-80 border-dashed " +
        (hover ? "border-accent bg-accent-soft" : "")
      }
    >
      <FileUp size={36} className="text-accent" />
      <h2 className="text-base font-semibold">Drop a local package here</h2>
      <p className="text-text-secondary">Pacman package · AppImage · tar archive</p>
      <Button
        onClick={async () => {
          const file = await open({ multiple: false, directory: false });
          if (file) choose(file);
        }}
      >
        Choose file
      </Button>
    </Card>
  );
}
