# frozen_string_literal: true

require "digest"
require_relative "source_slots"

module BlockEntries
  module_function

  def verify!(project, source)
    version = File.read(File.join(project, ".ruby-version")).strip
    reviewed = JSON.parse(File.read(File.join(__dir__, "block_sources.json"))).fetch(version)
    reviewed.each do |name, digest|
      raise "Changed Ruby source #{name}" unless Digest::SHA256.file(File.join(source, name)).hexdigest == digest
    end
    version
  end

  def entries(audit, existing, version)
    audit.shapes.filter_map do |id, shape|
      next if shape != "BlockParameterNode" || existing.key?(id)
      locations = audit.sites.fetch(id)
      raise "Ambiguous parameter" unless locations.one?
      { id: id, site: locations.first, version: version, entry: "::Proc | nil",
        requires: "ordinary materialization of a valid VM block handler before assignment",
        scope: "initial value only", lean: false }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  project, source, output = ARGV
  version = BlockEntries.verify!(project, source)
  audit = SourceSlots.new
  audit.scan(project)
  rows = BlockEntries.entries(audit, inventory(project), version)
  File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) do |file|
    file.puts JSON.generate(rows)
  end
  p version: version, entries: rows.size
end
