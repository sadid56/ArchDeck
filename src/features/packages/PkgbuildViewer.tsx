type PkgbuildGroup = "source" | "security" | "deps" | "meta";

const PKGBUILD_GROUPS: Record<PkgbuildGroup, { bg: string; text: string }> = {
  source: { bg: "bg-sky-500/8", text: "text-sky-300" },
  security: { bg: "bg-emerald-500/8", text: "text-emerald-300" },
  deps: { bg: "bg-amber-500/8", text: "text-amber-300" },
  meta: { bg: "bg-cyan-500/8", text: "text-cyan-300" },
};

function detectPkgbuildGroup(key: string): PkgbuildGroup | null {
  if (/^(source(_[a-z0-9_]+)?|url|noextract)$/.test(key)) return "source";
  if (
    /^(sha256sums|sha512sums|b2sums|md5sums|validpgpkeys)(_[a-z0-9_]+)?$/.test(
      key,
    )
  ) {
    return "security";
  }
  if (
    /^(depends|makedepends|optdepends|checkdepends|conflicts|provides|replaces)(_[a-z0-9_]+)?$/.test(
      key,
    )
  ) {
    return "deps";
  }
  if (
    /^(pkgname|pkgbase|pkgver|pkgrel|epoch|license|arch|pkgdesc)$/.test(key)
  ) {
    return "meta";
  }
  return null;
}

function annotatePkgbuild(raw: string) {
  let activeGroup: PkgbuildGroup | null = null;

  return raw.split("\n").map((line) => {
    const trimmed = line.trim();
    const isComment = trimmed.startsWith("#");
    const isFunc = /^(prepare|build|check|package[_a-z0-9-]*)\s*\(\)/.test(
      trimmed,
    );

    let lineGroup = activeGroup;
    if (!isComment) {
      const match = trimmed.match(/^([a-zA-Z0-9_]+)\s*=/);
      if (match) {
        const detected = detectPkgbuildGroup(match[1]);
        lineGroup = detected;
        const afterEq = trimmed.slice(match[0].length);
        activeGroup =
          afterEq.includes("(") && !afterEq.includes(")") ? detected : null;
      } else if (activeGroup && trimmed.includes(")")) {
        activeGroup = null;
      }
    }

    return { line, isComment, isFunc, lineGroup };
  });
}

export function PkgbuildViewer({ raw }: { raw: string }) {
  const annotated = annotatePkgbuild(raw);

  return (
    <div className="max-h-[48vh] overflow-auto rounded-xl border border-surface-border bg-[#0c0e14] p-3 font-mono text-xs leading-5">
      {annotated.map(({ line, isComment, isFunc, lineGroup }, i) => {
        const style = lineGroup ? PKGBUILD_GROUPS[lineGroup] : null;
        return (
          <div
            key={i}
            className={`flex gap-3 px-2 py-0.5 rounded ${style ? style.bg : ""}`}
          >
            <span className="w-7 shrink-0 text-right text-text-muted/40 select-none tabular-nums">
              {i + 1}
            </span>
            <span
              className={`whitespace-pre-wrap break-all select-text ${
                isComment
                  ? "text-text-muted/70 italic"
                  : isFunc
                    ? "text-violet-400 font-semibold"
                    : style
                      ? `${style.text} font-medium`
                      : "text-text-secondary"
              }`}
            >
              {line || " "}
            </span>
          </div>
        );
      })}
    </div>
  );
}
