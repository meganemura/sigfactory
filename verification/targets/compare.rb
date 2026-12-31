# frozen_string_literal: true

# Compares two runs of a target.
#   ruby verification/targets/compare.rb <first> <second>
#
# With two output folders of run.sh (each holds portable.json), it prints
# the errors of the last stage that only the first run has, those only the
# second has, with the count of each, and the untyped calls of each run.
# Two errors are the same when their path, line, column, id, and message
# are the same.
#
# With two kept documents of the Targets workflow (numbers.rb's JSON), or
# two kept run folders that hold one document per target, such as
# branches/<ref>/<run>/ and runs/<run>/ on the targets branch, it prints
# for each target both runs hold: every check line of the gem that one run
# alone has, the untyped calls, the methods tydy can rename (all asked, and
# those whose name nothing outside fixes), the refusals by reason, and the
# errors of the pipeline's last stage that one run alone has. The branch keeps
# no line, so for its documents it prints the ids whose count moved. So a branch
# run is read against a main run with no target run in the reader's own
# container.

require "json"
require_relative "last_stage"
require_relative "check_counts"

module Compare
  def self.lines(first, second)
    return stored(first, second) unless File.exist?(File.join(first, "portable.json"))

    before = LastStage.read(first)
    after = LastStage.read(second)
    gone = before.errors - after.errors
    came = after.errors - before.errors
    lines = ["#{before.name} #{before.errors.size} errors -> #{after.name} #{after.errors.size} errors"]
    lines << "untyped calls #{before.untyped} -> #{after.untyped}" if before.untyped && after.untyped
    lines << "only in the first (#{gone.size}):"
    lines.concat(gone.sort_by(&:order).map { "  #{_1.place} #{_1.id} #{_1.message}" })
    lines << "only in the second (#{came.size}):"
    lines.concat(came.sort_by(&:order).map { "  #{_1.place} #{_1.id} #{_1.message}" })
  end

  # Two documents, or two run folders, which are compared target by target.
  def self.stored(first, second)
    before = documents(first)
    after = documents(second)
    targets = before.keys & after.keys
    raise "#{first} and #{second} hold no target in common" if targets.empty?

    targets.sort.flat_map { documents_lines(before.fetch(_1), after.fetch(_1)) }
  end

  def self.documents(path)
    files = File.directory?(path) ? Dir[File.join(path, "*.json")].sort : [path]
    files.to_h do |file|
      document = JSON.parse(File.read(file))
      raise "#{file} is not a document of the Targets workflow" unless document.is_a?(Hash) && document["target"]

      [document.fetch("target"), document]
    end
  end

  def self.documents_lines(before, after)
    lines = ["#{before.fetch('target')}: #{label(before)} -> #{label(after)}"]
    overrides = [before, after].select { _1.dig("scarp", "executable_override") }
    overrides.each { lines << "  #{label(_1)} used SCARP_EXECUTABLE: the recorded version identifies the gem only" }
    if before["target_patch"] != after["target_patch"]
      patches = [before, after].map { _1["target_patch"] || "none" }
      lines << "  measured with another patch of the target (#{patches.join(' -> ')}), which moves the numbers by itself"
    end
    failed = [before, after].reject { _1.fetch("status").zero? }
    return lines + failed.map { "  #{label(_1)} failed (exit #{_1.fetch('status')})" } unless failed.empty?

    gaps = [before, after].flat_map do |run|
      CheckCounts.incomplete(run).map { "  #{label(run)} not comparable: #{_1} incomplete" }
    end
    return lines + gaps unless gaps.empty?

    versions = [before, after].map { _1.dig("scarp", "version") }
    lines << "  scarp version: #{versions.map { _1 || 'not recorded' }.join(' -> ')}" unless versions.first == versions.last
    lines.concat(flag_lines("check", before.dig("scarp", "flags"), after.dig("scarp", "flags")))
    lines.concat(gem_lines(before["gem"], after["gem"]))
    lines.concat(renamable_lines(before["renamable"], after["renamable"]))
    if before["renamable_tests"] || after["renamable_tests"]
      lines.concat(renamable_lines(before["renamable_tests"], after["renamable_tests"], suffix: " with tests"))
    end
    lines << "  pipeline errors #{before.fetch('errors')} -> #{after.fetch('errors')}, untyped calls #{before['untyped_calls']} -> #{after['untyped_calls']}"
    lines.concat(differences(before, after, "errors_by_id", "pipeline errors"))
  end

  def self.flag_lines(stage, before, after)
    sets = [before, after].map { _1&.uniq&.sort }
    return [] if sets.first == sets.last

    labels = sets.map do |flags|
      next "not recorded" unless flags

      flags.empty? ? "none" : flags.join(" ")
    end
    ["  #{stage} scarp flags: #{labels.join(' -> ')}"]
  end

  def self.label(document)
    "#{document['ref'] || 'main'} #{document.fetch('sigfactory').to_s[0, 7]}"
  end

  def self.gem_lines(before, after)
    return ["  gem: #{part_state(before)} -> #{part_state(after)}"] unless ok?(before) && ok?(after)

    ["  gem check lines #{before.fetch('check_lines')} -> #{after.fetch('check_lines')}, " \
     "untyped calls #{before.fetch('untyped_calls')} -> #{after.fetch('untyped_calls')}",
     *differences(before, after, "check_lines_by_id", "check lines")]
  end

  def self.renamable_lines(before, after, suffix: "")
    return ["  renamable#{suffix}: #{part_state(before)} -> #{part_state(after)}"] unless ok?(before) && ok?(after)

    lines = flag_lines("renamable#{suffix}", before["scarp_flags"], after["scarp_flags"])
    lines << "  renamable#{suffix} #{share(before)} -> #{share(after)}"
    lines << "  free names#{suffix} #{free_share(before)} -> #{free_share(after)}" if before.key?("fixed_names") && after.key?("fixed_names")
    reasons = (before.fetch("groups", {}).keys | after.fetch("groups", {}).keys).sort
    unless reasons.empty?
      lines << "  refusals#{suffix} #{before.fetch('refused')} -> #{after.fetch('refused')}: " +
               reasons.map { "#{_1} #{before.dig('groups', _1) || 0} -> #{after.dig('groups', _1) || 0}" }.join(", ")
    end
    lines
  end

  def self.ok?(part) = part && part.fetch("status").zero?

  def self.part_state(part)
    return "none" unless part

    part.fetch("status").zero? ? "ok" : "failed (exit #{part.fetch('status')})"
  end

  def self.share(renamable)
    "#{renamable.fetch('renamable') + renamable.fetch('renamable_with_other_assumptions')}/#{renamable.fetch('asked')}"
  end

  def self.free_share(renamable)
    "#{renamable.fetch('free_renamable')}/#{renamable.fetch('asked') - renamable.fetch('fixed_names')}"
  end

  # Every line that one side alone has. A line is its place, id, and
  # message, so a line moved by one column is another line. The documents
  # on the targets branch hold no lines, so for them it says which ids moved.
  def self.differences(before, after, ids, name)
    return only(before["lines"], after["lines"], name) if before["lines"] && after["lines"]

    first, second = [before, after].map { _1.fetch(ids) }
    moved = (first.keys | second.keys).sort.reject { first[_1] == second[_1] }
    moved.empty? ? [] : ["  #{name} by id: #{moved.map { "#{_1} #{first.fetch(_1, 0)} -> #{second.fetch(_1, 0)}" }.join(", ")}"]
  end

  def self.only(before, after, name)
    key = ->(line) { line.values_at("path", "line", "column", "id", "message") }
    order = ->(line) { [line["path"].to_s, line["line"].to_i, line["column"].to_i, line["id"].to_s, line["message"].to_s] }
    show = ->(line) { "    #{line['path']}:#{line['line']}:#{line['column']} #{line['id']} #{line['message']}" }
    gone = before.reject { |line| after.any? { key.(_1) == key.(line) } }
    came = after.reject { |line| before.any? { key.(_1) == key.(line) } }
    ["  #{name} only in the first (#{gone.size}):", *gone.sort_by(&order).map(&show),
     "  #{name} only in the second (#{came.size}):", *came.sort_by(&order).map(&show)]
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: compare.rb <first> <second>" unless ARGV.size == 2
  puts Compare.lines(*ARGV)
end
