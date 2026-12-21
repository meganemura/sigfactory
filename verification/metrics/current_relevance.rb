# frozen_string_literal: true

require "json"
require "sigfactory"

# Join historical Scarp calls only when the complete app/lib Ruby inventory
# matches the supplied source snapshot. No runtime receiver claim.
source, snapshot, report = ARGV
files = ->(root) { Dir.glob("{app,lib}/**/*.rb", base: root).sort }
paths = files.call(source)
abort "source inventory mismatch" if paths.empty? || paths != files.call(snapshot)
rows = JSON.parse(File.read(report)).fetch("files").group_by { |r| r.fetch("path") }
counts = paths.flat_map do |path|
  file = File.join(source, path)
  abort "source changed" unless File.binread(file) == File.binread(File.join(snapshot, path))

  Sigfactory::CurrentAttributes.read_only_lines(path, File.read(file)).map do |_, line|
    matches = rows.fetch(path).flat_map { |r| r.fetch("calls") }.select do |c|
      c.fetch("method_name") == "attributes" && c.fetch("start").fetch("line") == line
    end
    next :unmatched unless matches.one?

    call = matches.first
    call["receiver_type"] == "untyped" && call["kind"] == "untyped" && !call["method_decls"] ?
      :unknown_receiver : :other
  end
end
facts = Sigfactory::Facts.load(File.join(snapshot, ".sigfactory/facts.json"))
abort "no namespace facts" if facts.namespaces.empty?
writer = Sigfactory::Signatures::Writer.new(facts, Sigfactory::Declarations.new, files: false)
p files: paths.size, sites: counts.tally, namespaces: facts.namespaces.size,
  facts_only_readers: writer.current_attributes.size
