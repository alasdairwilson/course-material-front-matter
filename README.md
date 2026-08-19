# Course material front-matter validation

GitHub Action for validating Gutenberg course-material metadata and filesystem references.

```yaml
- name: Validate course material
  uses: alasdairwilson/course-material-front-matter@main
  with:
    directory: "."
```

The validator checks YAML front matter at material, theme, course, and section level; required fields and common types; attribution objects; and that listed themes, courses, and sections exist. It tolerates extra metadata used by older material, since Gutenberg ignores unknown fields. It accepts flat `files` lists, lists of track lists, and named tracks, including the grouped shape being added to Gutenberg.

Dependency targets are intentionally not checked: they can refer to material in other repositories aggregated by a Gutenberg deployment.

Run locally with `node src/index.js path/to/material`. The published action runs the bundled `dist/index.js` with Node 22.
