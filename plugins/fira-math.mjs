// Re-renders each equation as MathML Core so theme.css can set it in Fira Math.

import fs from 'node:fs';
import path from 'node:path';
// js-yaml 5 has no default export
import { load as loadYaml } from 'js-yaml';
import temml from 'temml';

const warn = (file, text) => file.message(`fira-math: ${text}`, undefined, 'fira-math');

// A part's tree carries its page's path with a fragment, as in paper.md#parts.abstract
const sourcePath = (file) => file?.path?.replace(/#[^/]*$/, '');

// A macro is a string or an object with the string under `macro`
const asMacros = (math) =>
  Object.fromEntries(
    Object.entries(math ?? {}).map(([key, value]) => [key, typeof value === 'string' ? value : value?.macro]),
  );

const cache = new Map();

// MyST leaves no trace of a macro on the node, so this reads the source file again
function readMacros(file, source, parse) {
  if (!cache.has(source)) {
    let macros = {};
    try {
      macros = asMacros(parse(fs.readFileSync(source, 'utf8')));
    } catch (error) {
      warn(file, `no macros read from ${source} (${error.message})`);
    }
    cache.set(source, macros);
  }
  return cache.get(source);
}

// The search starts at the page, because a build can start in another directory
function projectMacros(file) {
  let dir = path.dirname(path.resolve(sourcePath(file) ?? '.'));
  while (!fs.existsSync(path.join(dir, 'myst.yml'))) {
    const parent = path.dirname(dir);
    if (parent === dir) {
      warn(file, 'no myst.yml above this page, so no project macros');
      return {};
    }
    dir = parent;
  }
  return readMacros(file, path.join(dir, 'myst.yml'), (text) => loadYaml(text)?.project?.math);
}

function pageMacros(file) {
  const source = sourcePath(file);
  if (!source) return {};
  return readMacros(file, source, (text) => {
    if (source.endsWith('.ipynb')) return JSON.parse(text)?.metadata?.math;
    const frontmatter = /^---\r?\n([\s\S]*?)\r?\n---/.exec(text)?.[1];
    // js-yaml 5 rejects an empty input
    return frontmatter?.trim() ? loadYaml(frontmatter)?.math : undefined;
  });
}

const firaMathTransform = {
  name: 'fira-math',
  doc: 'Re-renders each equation as MathML Core so the site can set it in Fira Math',
  // This stage runs after MyST's own math transform, so node.html already holds KaTeX
  stage: 'document',
  plugin: (_opts, utils) => (tree, file) => {
    const macros = { ...projectMacros(file), ...pageMacros(file) };
    let replaced = 0;
    let kept = 0;
    for (const node of utils.selectAll('math,inlineMath', tree)) {
      if (!node.html || !node.value) continue;
      try {
        node.html = temml.renderToString(node.value, {
          displayMode: node.type === 'math',
          macros: { ...macros },
          throwOnError: true,
        });
        replaced += 1;
      } catch {
        kept += 1;
      }
    }
    if (kept > 0) warn(file, `${replaced} equations set in Fira Math, ${kept} left in KaTeX's own fonts`);
  },
};

export default {
  name: 'Fira Math',
  transforms: [firaMathTransform],
};
