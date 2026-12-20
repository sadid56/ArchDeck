export type Section = "sources" | "checks" | "scripts" | "dependencies";
type Finding = { label: string; hint: string; token: string; urgent?: boolean };

function section(key: string): Section | undefined {
  if (/^(source|url|noextract)(_|$)/.test(key)) return "sources";
  if (/^(?:sha(?:1|224|256|384|512)sums|b2sums|md5sums|validpgpkeys)(_|$)/.test(key))
    return "checks";
  if (/^(?:depends|makedepends|optdepends|checkdepends|conflicts|provides|replaces)(_|$)/.test(key))
    return "dependencies";
  if (key === "install") return "scripts";
}

// A reading aid only. Never source the PKGBUILD or expand shell expressions.
function scan(line: string, initialQuote: string) {
  let quote = initialQuote;
  let depth = 0;
  let end = line.length;
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (c === "\\" && quote !== "'") {
      i++;
      continue;
    }
    if (quote) {
      if (c === quote) quote = "";
    } else if (c === '"' || c === "'") quote = c;
    else if (c === "#" && (!i || /[\s;(]/.test(line[i - 1]))) {
      end = i;
      break;
    } else if (c === "(") depth++;
    else if (c === ")") depth--;
  }
  return { code: line.slice(0, end), depth, quote };
}

function finding(code: string, group?: Section, key?: string): Finding | undefined {
  const pipe = code.match(/\|\s*(?:\/usr)?(?:\/bin\/)?(?:ba|z|da)?sh\b/);
  if (pipe)
    return {
      token: pipe[0],
      urgent: true,
      label: "Piped to a shell",
      hint: "Inspect what produces this input. The shell can run it as code.",
    };
  const command = code.match(
    /(?:^|[\s;(\u0060|&])(?:\/usr\/bin\/)?(sudo|doas|pkexec|eval)(?=\s|$)/,
  );
  if (command)
    return {
      token: command[1],
      urgent: true,
      label: command[1] === "eval" ? "Dynamic command" : "Elevated privileges",
      hint:
        command[1] === "eval"
          ? "Trace how this command is assembled before it runs."
          : "Check why this build requests administrator access.",
    };
  if (group === "checks" && /\bSKIP\b/.test(code))
    return {
      token: "SKIP",
      label: "Checksum skipped",
      hint: "Match this entry to the same position in source. Look for a signature or pinned commit.",
    };
  if (key === "install")
    return {
      token: key,
      label: "Install script",
      hint: "Read the referenced .install file in the AUR repository. It can run during installation or upgrade.",
    };
  if (/\bhttp:\/\//i.test(code) && key !== "url")
    return {
      token: code.match(/http:\/\//i)![0],
      label: "Unencrypted URL",
      hint: "Check the download address and verify the file against a trusted hash or signature.",
    };
  const download = code.match(/(?:^|[\s;(\u0060|&])(?:\/usr\/bin\/)?(curl|wget)(?=\s|$)/);
  if (download && group !== "dependencies")
    return {
      token: download[1],
      label: "Extra download",
      hint: "Check where this command downloads from and how the result is verified.",
    };
  if (group === "checks" && key && /^(md5|sha1)sums/.test(key))
    return {
      token: key,
      label: "Legacy hash",
      hint: "Look for a stronger checksum or a verified signature for these files.",
    };
  if (group === "sources" && /git\+/.test(code) && !/#(?:commit|tag)=/.test(code))
    return {
      token: "git+",
      label: "Moving Git source",
      hint: "Check which revision will be built. A branch can change between builds.",
    };
}

export function reviewPkgbuild(raw: string) {
  let array: Section | undefined;
  let depth = 0,
    quote = "";
  const targets: Record<Section | "attention", number[]> = {
    attention: [],
    sources: [],
    checks: [],
    scripts: [],
    dependencies: [],
  };
  const lines = raw.split("\n").map((text, i) => {
    const parsed = scan(text, quote);
    const code = parsed.code;
    const key = code.match(/^\s*([A-Za-z_]\w*)\s*\+?=/)?.[1];
    const func = code.match(/^\s*(?:function\s+)?([\w@.+-]+)\s*\(\s*\)/)?.[1];
    const group = array ?? (func ? "scripts" : key ? section(key) : undefined);
    if (group && !array) targets[group].push(i);
    if (array || (group && key && /=\s*\(/.test(code))) {
      depth += parsed.depth;
      array = depth > 0 ? group : undefined;
      quote = array ? parsed.quote : "";
      if (!array) depth = 0;
    }
    const flag = finding(code, group, key);
    if (flag) targets.attention.push(i);
    return { text, code, group, key, func, flag };
  });
  // Keep the file in its original order. Prioritize the jump list only.
  targets.attention.sort(
    (a, b) => Number(!!lines[b].flag?.urgent) - Number(!!lines[a].flag?.urgent),
  );
  targets.sources.sort(
    (a, b) =>
      Number(!lines[a].key?.startsWith("source")) - Number(!lines[b].key?.startsWith("source")),
  );
  return { lines, targets };
}
