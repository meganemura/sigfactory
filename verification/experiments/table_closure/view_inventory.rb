# frozen_string_literal: true

require "rbs"
require_relative "source_slots"
require_relative "withdrawal"

# Classify generated answers only after finding their exact interface
# declarations. Neither name equality nor an identical result merges bodies.
module ViewInventory
  module_function

  def interfaces(text)
    return [] unless text.include?("::_View")
    RBS::Parser.parse_signature(text).last.grep(RBS::AST::Declarations::Interface).flat_map do |decl|
      next [] unless decl.name.to_s.end_with?("::_View")
      decl.members.grep(RBS::AST::Members::MethodDefinition).map do |member|
        "m:#{decl.name}##{member.name}"
      end
    end
  end

  def report(project, ledger)
    methods = Dir.glob("sig/sigfactory/**/*.rbs", base: project).flat_map do |path|
      interfaces(File.read(File.join(project, path)))
    end.tally
    source = SourceSlots.new
    source.scan(project)
    current = inventory(project)
    active = ledger.reject { |row| row.fetch("shape") == "absent" }
    raise "Unpaired inventory" unless active.map { _1.fetch("id") }.sort == current.keys.sort
    groups = active.group_by do |row|
      id = row.fetch("id")
      if methods[id] == 1
        raise "Unexpected source overlap" if source.sites.key?(id)
        :view_interface
      elsif source.sites.key?(id)
        :lexical
      else
        :unmatched
      end
    end
    groups.each do |group, rows|
      p [group, rows.size, rows.map { _1["shape"] }.tally, rows.count { _1["movement"] == "removed" }]
      if group == :lexical
        rows.group_by { _1["id"][0] }.each do |kind, subset|
          p [kind, subset.map { _1["shape"] }.tally, subset.count { _1["shape"] == "specified" && _1["movement"] == "unchanged" }]
        end
      end
      next unless group == :view_interface
      p owners: rows.map { _1["id"].split("#").first }.uniq.size,
        names: rows.map { _1["id"].split("#").last }.uniq.size
    end
    groups
  end
end

if $PROGRAM_NAME == __FILE__
  project, ledger = ARGV
  ViewInventory.report(project, JSON.parse(File.read(ledger)).fetch("slots"))
end
