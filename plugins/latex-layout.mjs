// A `latex` directive: raw LaTeX that the LaTeX export keeps as written, and that the site and the
// Typst PDF get without the layout commands MyST's parser stops on.

// A command missing here still reaches the parser and raises its own error
const LAYOUT_REWRITES = [
  [/\\setlength\s*\{\\[A-Za-z]+\}\s*\{[^{}]*\}/g, ''],
  [/\\addlinespace(\s*\[[^\]]*\])?/g, ''],
  [/\\raggedright\b\s*/g, ''],
  [/\\par\b/g, ''],
  [/\{\\itshape\s+([^{}]*)\}/g, '{\\textit{$1}}'],
  [/\{\\bfseries\s+([^{}]*)\}/g, '{\\textbf{$1}}'],
];

export const parsedCopy = (body) =>
  LAYOUT_REWRITES.reduce((text, [pattern, replacement]) => text.replace(pattern, replacement), body);

const latexDirective = {
  name: 'latex',
  doc: 'Raw LaTeX written verbatim into LaTeX exports and parsed, without its layout commands, for the site and Typst',
  body: { type: String, doc: 'LaTeX source', required: true },
  run(data) {
    const body = data.body ?? '';
    // The LaTeX export writes `tex`; the parser reads `value`
    return [{ type: 'raw', lang: 'latex', tex: `\n${body}\n`, value: parsedCopy(body) }];
  },
};

export default {
  name: 'LaTeX layout',
  directives: [latexDirective],
};
