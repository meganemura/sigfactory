# frozen_string_literal: true

require "json"
require "set"
require "tmpdir"
require "open3"
require "fileutils"
require "digest"
require File.expand_path(ARGV.fetch(0))

# Optional ablation. Never use these names as dispatch evidence.
if ENV["TAIL_LIMIT"] == "1"
  Sigfactory::GenericTails.singleton_class.prepend(Module.new do
    def tail_range(node, bytes)
      range = super
      range if range && %i[transaction map].include?(node.body.body.last.name)
    end
  end)
end

def check(dir, paths)
  output = File.join(dir, "result.json")
  FileUtils.rm_f(output)
  _, _, result = Open3.capture3("scarp", "check", "--format=json", "--calls", "--results",
                               "--output=#{output}", chdir: dir)
  raise "checker failed" unless [0, 1].include?(result.exitstatus)
  files = JSON.parse(File.read(output)).fetch("files").group_by { |f| f.fetch("path") }
  rows = {}
  health = paths.map do |path|
    group = files.fetch(path)
    raise unless group.one?
    f = group.first
    f.fetch("results").each do |r|
      key = [path, r.fetch("start").fetch("line"), *r.values_at("class_name", "method_name", "singleton")]
      raise "duplicate definition" if rows.key?(key)
      rows[key] = r.fetch("body_type")
    end
    f.values_at("status", "diagnostics", "unchecked")
  end
  [rows, [result.exitstatus, health]]
end

_, root, saved = ARGV
Dir.mktmpdir do |dir|
  %w[app lib sig Steepfile].each do |name|
    src = File.join(saved, name)
    raise "symlink" if File.symlink?(src) || Dir.glob("**/*", File::FNM_DOTMATCH, base: src).any? { |f| File.symlink?(File.join(src, f)) }
    FileUtils.cp_r(src, dir)
  end
  paths = Dir.glob("{app,lib}/**/*.rb", base: root).sort
  raise if paths.empty? || paths != Dir.glob("{app,lib}/**/*.rb", base: dir).sort
  paths.each { |f| raise unless FileUtils.compare_file(File.join(root, f), File.join(dir, f)) }
  sig = Dir.glob("sig/sigfactory/**/*.rbs", base: dir).sort
  raise if sig.empty?
  hash = Digest::SHA256.new
  sig.each { |f| hash << f << "\0" << File.binread(File.join(dir, f)) << "\0" }
  before, initial = check(dir, paths)
  sites = paths.flat_map do |path|
    file = File.join(dir, path)
    change = Sigfactory::GenericTails.rewrite(File.read(file))
    File.write(file, change.text) unless change.defs.empty?
    change.defs.map { |line| [path, line] }
  end
  after, final = check(dir, paths)
  raise "different definitions" unless before.keys.to_set == after.keys.to_set
  changes = before.keys.select { |k| before[k] != after[k] }
  p files: paths.size, signatures: hash.hexdigest, rewritten: sites.size,
    matched: (sites & before.keys.map { |k| k.first(2) }).size,
    stable_diagnostics: initial == final, changed: changes.size,
    changes: changes.map { |k| [sites.include?(k.first(2)), before[k].include?("untyped"), after[k].include?("untyped")] }.tally
end
