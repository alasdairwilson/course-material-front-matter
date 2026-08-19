#!/usr/bin/env ruby
require "yaml"

ROOT = File.expand_path(ARGV.fetch(0, "."))
errors = []

def read_doc(path, errors)
  text = File.read(path)
  match = text.match(/\A---\s*\n(.*?)\n---\s*(?:\n|\z)/m)
  unless match
    errors << "#{path}: missing YAML front matter"
    return {}
  end
  YAML.safe_load(match[1], aliases: true) || {}
rescue Psych::Exception => e
  errors << "#{path}: invalid YAML (#{e.message.lines.first.strip})"
  {}
end

def fields(attrs, path, _allowed, required, errors)
  unless attrs.is_a?(Hash)
    errors << "#{path}: front matter must be a mapping"
    return
  end
  required.each { |key| errors << "#{path}: missing required field #{key.inspect}" unless attrs.key?(key) }
end

def string(attrs, key, path, errors)
  errors << "#{path}: #{key} must be a string" if attrs.key?(key) && !attrs[key].is_a?(String)
end

def strings(attrs, key, path, errors)
  return unless attrs.key?(key)
  value = attrs[key]
  return if value.nil?
  errors << "#{path}: #{key} must be an array of strings" unless value.is_a?(Array) && value.all? { |v| v.is_a?(String) }
end

def attributions(attrs, path, errors)
  return unless attrs.key?("attribution")
  value = attrs["attribution"]
  unless value.is_a?(Array) && value.all? { |v| v.is_a?(Hash) }
    errors << "#{path}: attribution must be an array of objects"
    return
  end
  value.each_with_index do |item, index|
    %w[citation url image license].each do |key|
      errors << "#{path}: attribution[#{index}] missing #{key.inspect}" unless item.key?(key)
      errors << "#{path}: attribution[#{index}].#{key} must be a string" if item.key?(key) && !item[key].is_a?(String)
    end
  end
end

def section(path, errors)
  attrs = read_doc(path, errors)
  fields(attrs, path, %w[name dependsOn tags learningOutcomes attribution], [], errors)
  string(attrs, "name", path, errors)
  %w[dependsOn tags learningOutcomes].each { |key| strings(attrs, key, path, errors) }
  attributions(attrs, path, errors)
end

material_path = File.join(ROOT, "index.md")
material = read_doc(material_path, errors)
fields(material, material_path, %w[id name themes], %w[id name themes], errors)
%w[id name].each { |key| string(material, key, material_path, errors) }
strings(material, "themes", material_path, errors)

if material["themes"].is_a?(Array) && material["themes"].all? { |v| v.is_a?(String) }
  material["themes"].each do |theme_id|
    theme_path = File.join(ROOT, theme_id, "index.md")
    unless File.file?(theme_path)
      errors << "#{material_path}: theme #{theme_id.inspect} does not exist"
      next
    end
    theme = read_doc(theme_path, errors)
    fields(theme, theme_path, %w[id name summary courses dependsOn], %w[id name courses], errors)
    %w[id name summary].each { |key| string(theme, key, theme_path, errors) }
    strings(theme, "dependsOn", theme_path, errors)
    strings(theme, "courses", theme_path, errors)
    next unless theme["courses"].is_a?(Array) && theme["courses"].all? { |v| v.is_a?(String) }
    theme["courses"].each do |course_id|
      course_path = File.join(ROOT, theme_id, course_id, "index.md")
      unless File.file?(course_path)
        errors << "#{theme_path}: course #{course_id.inspect} does not exist"
        next
      end
      course = read_doc(course_path, errors)
      fields(course, course_path, %w[id name summary files dependsOn learningOutcomes attribution], %w[id name files], errors)
      %w[id name summary].each { |key| string(course, key, course_path, errors) }
      %w[dependsOn learningOutcomes].each { |key| strings(course, key, course_path, errors) }
      attributions(course, course_path, errors)
      raw_files = course["files"]
      files = if raw_files.is_a?(Array) && raw_files.all? { |v| v.is_a?(String) }
        [raw_files]
      elsif raw_files.is_a?(Array) && raw_files.all? { |v| v.is_a?(Array) || (v.is_a?(String) && false) }
        raw_files
      elsif raw_files.is_a?(Array) && raw_files.each_slice(2).all? { |title, track| title.is_a?(String) && track.is_a?(Array) }
        raw_files.each_slice(2).map(&:last)
      else
        nil
      end
      unless files
        errors << "#{course_path}: files must be a flat list, list of tracks, or named tracks"
        next
      end
      files.flatten.each do |file|
        unless file.is_a?(String)
          errors << "#{course_path}: files entries must be strings"
          next
        end
        section_path = File.join(ROOT, theme_id, course_id, file)
        if File.file?(section_path)
          section(section_path, errors)
        else
          errors << "#{course_path}: section #{file.inspect} does not exist"
        end
      end
    end
  end
end

if errors.empty?
  puts "Course material front matter is valid."
else
  errors.each { |error| warn "::error::#{error}" }
  warn "#{errors.length} validation error#{errors.length == 1 ? '' : 's'} found."
  exit 1
end
