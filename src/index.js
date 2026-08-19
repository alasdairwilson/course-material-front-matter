const fs = require("node:fs")
const path = require("node:path")
const YAML = require("yaml")

const root = path.resolve(process.argv[2] || process.env.INPUT_DIRECTORY || ".")
const errors = []

function readDocument(file) {
  const text = fs.readFileSync(file, "utf8")
  const match = text.match(/^---\s*\n([\s\S]*?)\n---\s*(?:\n|$)/)
  if (!match) {
    errors.push(`${file}: missing YAML front matter`)
    return {}
  }
  try {
    const value = YAML.parse(match[1]) || {}
    console.log(`✓ ${path.relative(root, file)}`)
    return value
  } catch (error) {
    errors.push(`${file}: invalid YAML (${error.message.split("\n")[0]})`)
    return {}
  }
}

function fields(value, file, required) {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    errors.push(`${file}: front matter must be a mapping`)
    return
  }
  for (const key of required) if (!(key in value)) errors.push(`${file}: missing required field "${key}"`)
}

function string(value, key, file) {
  if (key in value && typeof value[key] !== "string") errors.push(`${file}: ${key} must be a string`)
}

function strings(value, key, file) {
  if (!(key in value) || value[key] == null) return
  if (!Array.isArray(value[key]) || value[key].some((item) => typeof item !== "string")) {
    errors.push(`${file}: ${key} must be an array of strings`)
  }
}

function attributions(value, file) {
  if (!("attribution" in value)) return
  if (!Array.isArray(value.attribution) || value.attribution.some((item) => !item || typeof item !== "object")) {
    errors.push(`${file}: attribution must be an array of objects`)
    return
  }
  value.attribution.forEach((item, index) => {
    for (const key of ["citation", "url", "image", "license"]) {
      if (!(key in item)) errors.push(`${file}: attribution[${index}] missing "${key}"`)
      else if (typeof item[key] !== "string") errors.push(`${file}: attribution[${index}].${key} must be a string`)
    }
  })
}

function validateSection(file) {
  const value = readDocument(file)
  fields(value, file, [])
  if (value && typeof value === "object") {
    string(value, "name", file)
    for (const key of ["dependsOn", "tags", "learningOutcomes"]) strings(value, key, file)
    attributions(value, file)
  }
}

const materialFile = path.join(root, "index.md")
const material = readDocument(materialFile)
fields(material, materialFile, ["id", "name", "themes"])
if (material && typeof material === "object") {
  string(material, "id", materialFile)
  string(material, "name", materialFile)
  strings(material, "themes", materialFile)
}

if (Array.isArray(material.themes) && material.themes.every((item) => typeof item === "string")) {
  for (const themeId of material.themes) {
    const themeFile = path.join(root, themeId, "index.md")
    if (!fs.existsSync(themeFile)) {
      errors.push(`${materialFile}: theme "${themeId}" does not exist`)
      continue
    }
    const theme = readDocument(themeFile)
    fields(theme, themeFile, ["id", "name", "courses"])
    for (const key of ["id", "name", "summary"]) string(theme, key, themeFile)
    strings(theme, "dependsOn", themeFile)
    strings(theme, "courses", themeFile)
    if (!Array.isArray(theme.courses) || !theme.courses.every((item) => typeof item === "string")) continue
    for (const courseId of theme.courses) {
      const courseFile = path.join(root, themeId, courseId, "index.md")
      if (!fs.existsSync(courseFile)) {
        errors.push(`${themeFile}: course "${courseId}" does not exist`)
        continue
      }
      const course = readDocument(courseFile)
      fields(course, courseFile, ["id", "name", "files"])
      for (const key of ["id", "name", "summary"]) string(course, key, courseFile)
      for (const key of ["dependsOn", "learningOutcomes"]) strings(course, key, courseFile)
      attributions(course, courseFile)
      const raw = course.files
      let tracks
      if (Array.isArray(raw) && raw.every((item) => typeof item === "string")) tracks = [raw]
      else if (Array.isArray(raw) && raw.every(Array.isArray)) tracks = raw
      else if (Array.isArray(raw) && raw.every((item, index) => index % 2 === 0 ? typeof item === "string" : Array.isArray(item))) tracks = raw.filter((_, index) => index % 2 === 1)
      else errors.push(`${courseFile}: files must be a flat list, list of tracks, or named tracks`)
      if (!tracks) continue
      for (const file of tracks.flat()) {
        if (typeof file !== "string") {
          errors.push(`${courseFile}: files entries must be strings`)
          continue
        }
        const sectionFile = path.join(root, themeId, courseId, file)
        if (fs.existsSync(sectionFile)) validateSection(sectionFile)
        else errors.push(`${courseFile}: section "${file}" does not exist`)
      }
    }
  }
}

if (errors.length) {
  for (const error of errors) console.error(`::error::${error}`)
  console.error(`${errors.length} validation error${errors.length === 1 ? "" : "s"} found.`)
  process.exit(1)
}
console.log("Course material front matter is valid.")
