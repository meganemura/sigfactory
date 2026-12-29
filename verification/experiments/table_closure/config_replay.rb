# frozen_string_literal: true

require_relative "config_control"
require_relative "../../../lib/sigfactory/parameters"

def source_set(root)
  sources = Dir.glob("{app,lib,test,spec,config}/**/*.rb", base: root).to_h do |path|
    [path, File.read(File.join(root, path))]
  end
  Dir.glob("bin/*", base: root).each do |path|
    next unless File.file?(File.join(root, path))
    text = File.read(File.join(root, path))
    sources[path] = text if text.lines.first.to_s.include?("ruby")
  end
  sources
end

ARGV.each do |root|
  all = source_set(root)
  results = ConfigControl.fragment(GammaSplit.hypotheses).map do |fragment|
    path = "config/sigfactory.rb"
    texts = all.merge(path => all.fetch(path) + "\n" + fragment)
    Sigfactory::Redefined.definitions(texts).map { |x| [x.path, x.line, x.label] }.tally
  end
  old, fresh = results
  delta = (old.keys | fresh.keys).filter_map do |key|
    n = fresh.fetch(key, 0) - old.fetch(key, 0)
    [key.last, n] unless n.zero?
  end
  p files: all.size, definitions: results.map { _1.values.sum }, changes: delta.tally
end
