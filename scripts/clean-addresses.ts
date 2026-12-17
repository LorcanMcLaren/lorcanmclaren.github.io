// Runs after Quarto builds the site (see post-render in _quarto.yml).
// 1. Drops "index.html" from links, redirects and the sitemap, so addresses read /teaching/.
// 2. Copies the academic CV to its old address, /cv/index.pdf, so old links stay current.

const out = "docs";
const skip = ["site_libs", "llms-for-social-scientists", "codebook-lab"]; // the last two are separate projects

function clean(dir: string) {
  for (const entry of Deno.readDirSync(dir)) {
    const path = `${dir}/${entry.name}`;
    if (entry.isDirectory) {
      if (dir !== out || !skip.includes(entry.name)) clean(path);
    } else if (entry.name.endsWith(".html")) {
      const before = Deno.readTextFileSync(path);
      const after = before
        .replace(/href="(?!https?:)([^"#?]*?)index\.html(?=["#?])/g, (_, base) => `href="${base || "./"}`)
        .replace(/(var redirects = \{[^\n]*)/, (line) => line.replace(/\/index\.html"/g, '/"'))
        .replace("location.replace(redirect);", "location.replace(redirect + window.location.hash);");
      if (after !== before) Deno.writeTextFileSync(path, after);
    }
  }
}
clean(out);

const sitemap = `${out}/sitemap.xml`;
const seen = new Map<string, string>();
const xml = Deno.readTextFileSync(sitemap).replace(/index\.html<\/loc>/g, "</loc>");
for (const url of xml.match(/\s*<url>[\s\S]*?<\/url>/g) ?? []) {
  seen.set(url.match(/<loc>(.*?)<\/loc>/)![1], url);
}
Deno.writeTextFileSync(sitemap, xml.replace(/\s*<url>[\s\S]*<\/url>/, [...seen.values()].join("")));

Deno.copyFileSync(`${out}/cv/Lorcan-McLaren-Academic-CV.pdf`, `${out}/cv/index.pdf`);
