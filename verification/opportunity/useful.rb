# frozen_string_literal: true

# Counts what the types of a run give the author of the app: the calls the
# app's own code writes whose receiver has a type, so that a misspelled
# method is refused and an editor can list the methods, and the arguments
# that have one. A call on self or on a constant always has a receiver
# type, so neither counts.
#
#   ruby useful.rb name=checker.json [name=checker.json ...]
#
# checker.json is what `scarp check --format=json --calls --results` prints
# after a run. The rows are the folders under app/, with lib/ as one.
#
# Boundary: it reads the checker's document alone. A receiver counts as
# typed when its type is not untyped; a part of it may still be.
require "json"

module OpportunityUse
  Row = Struct.new(:receivers, :known, :arguments, :typed) do
    def add(other) = Row.new(*to_a.zip(other.to_a).map(&:sum))
  end

  def self.folder(path) = path[%r{\Aapp/([^/]+)/}, 1] || path[%r{\A[^/]+}]

  def self.rows(document)
    rows = Hash.new { |all, name| all[name] = Row.new(0, 0, 0, 0) }
    document.fetch("files").each do |file|
      next unless file["kind"] == "ruby" && file["calls"] && file["path"].match?(%r{\A(app|lib)/})

      row = rows[folder(file["path"])]
      file["calls"].each do |call|
        receiver = call["receiver"]
        if receiver && !%w[const self].include?(receiver["node"])
          row.receivers += 1
          row.known += 1 unless receiver["type"].to_s == "untyped"
        end
        types = (call["arguments"] || []).map { _1["type"] } + (call["keywords"] || {}).values
        row.arguments += types.size
        row.typed += types.count { _1.to_s != "untyped" }
      end
    end
    rows
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.to_h { |each| each.split("=", 2) }.transform_values { OpportunityUse.rows(JSON.parse(File.read(_1))) }
  abort File.read(__FILE__)[/^#   ruby.*$/] if runs.empty?

  folders = runs.values.flat_map(&:keys).uniq.sort
  blank = OpportunityUse::Row.new(0, 0, 0, 0)
  puts ["folder", *runs.keys.flat_map { ["#{_1} receivers", "#{_1} arguments"] }].join("\t")
  [*folders, "all"].each do |folder|
    cells = runs.values.flat_map do |rows|
      row = folder == "all" ? rows.values.reduce(blank, :add) : rows.fetch(folder, blank)
      ["#{row.known}/#{row.receivers}", "#{row.typed}/#{row.arguments}"]
    end
    puts [folder, *cells].join("\t")
  end
end
