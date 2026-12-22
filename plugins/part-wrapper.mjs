// Wraps each part the site theme has no slot for in a class, so theme.css can label or hide it.

const WRAPPED_PARTS = ['declaration', 'dedication', 'epigraph', 'graphical_abstract', 'biography'];

const partWrapperTransform = {
  name: 'part-wrapper',
  doc: 'Wraps each part the theme gives no backmatter slot in a class the site can label',
  stage: 'document',
  plugin: (_opts, utils) => (tree) => {
    for (const node of utils.selectAll('block', tree)) {
      const part = node.data?.part;
      if (!WRAPPED_PARTS.includes(part)) continue;
      const className = `ark-part-${part.replaceAll('_', '-')}`;
      const children = node.children ?? [];
      // The dev server runs this again on a tree it already wrapped
      if (children[0]?.type === 'div' && children[0].class === className) continue;
      // A div and not a heading: Typst drops the div, but would print a second, numbered heading
      node.children = [{ type: 'div', class: className, children }];
    }
  },
};

export default {
  name: 'Part wrapper',
  transforms: [partWrapperTransform],
};
