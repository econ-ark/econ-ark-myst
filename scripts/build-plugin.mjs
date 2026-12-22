// Bundle plugins/fira-math.mjs with its dependencies, for sites that load it from a URL.
//
//   node scripts/build-plugin.mjs [outfile]
//
// The bundle travels alone, so the license of each inlined package goes at its top.
import { readFileSync } from "node:fs";
import { build } from "esbuild";

const read = (path) => readFileSync(path, "utf8");
const { dependencies } = JSON.parse(read("package.json"));
const notices = Object.entries(dependencies).map(
  ([name, version]) => `/*!\n${name} ${version}\n\n${read(`node_modules/${name}/LICENSE`).trim()}\n*/`,
);

await build({
  entryPoints: ["plugins/fira-math.mjs"],
  bundle: true,
  format: "esm",
  platform: "node",
  preserveSymlinks: true,
  banner: { js: notices.join("\n") },
  outfile: process.argv[2] ?? "plugins/fira-math.bundle.mjs",
  allowOverwrite: true,
  logLevel: "error",
});
