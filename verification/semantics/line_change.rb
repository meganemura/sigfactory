# frozen_string_literal: true

require "json"
require "open3"
require "tmpdir"
require "rbconfig"
require_relative "derived_changes"

# A controlled experiment on fresh Shop copies. Keep the requested type
# fixed and vary just one statement. A match is relative to Core Ruby.
module LineChange
  extend self
  ROOT = File.expand_path("../..", __dir__)
  PATH = "lib/cart.rb"
  SOURCE = <<~SOURCE
    class Cart
      def price; 7; end
      def label; "Ready"; end
      def touch
        mystery
      end
    end
  SOURCE

  def run(dir, source)
    %w[lib config sig].each { Dir.mkdir(File.join(dir, _1)) }
    File.write(File.join(dir, "shop.gemspec"), "Gem::Specification.new { |s| s.name = 'shop' }")
    File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
    File.write(File.join(dir, "Steepfile"), "target :lib do\n  signature 'sig'\n  check 'lib'\nend\n")
    File.write(File.join(dir, PATH), source)
    output, status = Open3.capture2(RbConfig.ruby, "-I#{ROOT}/lib", "#{ROOT}/exe/sigfactory",
      "assumed", "--derived", "--line-premises", "--json", chdir: dir)
    raise "comparison failed" unless status.success?

    rows = output.lines.map { JSON.parse(_1) }
    raise "missing comparisons" unless rows.map { [_1.fetch("rule"), _1.fetch("conditional", false)] } ==
      [false, true].product(%w[ivar result]).map(&:reverse)

    rows
  end

  def matches(rows)
    rows.flat_map do |row|
      row.fetch("decisions").filter_map do |decision|
        next unless decision.fetch("reason") == "same"
        next unless decision.fetch("sites").empty?

        decision.fetch_values("rule", "owner", "name", "existing")
      end
    end
  end

  def experiment
    sources = [SOURCE, SOURCE.sub("mystery", "nil")]
    changes = SOURCE.lines.zip(sources.last.lines).each_index.select { |i| SOURCE.lines[i] != sources.last.lines[i] }
    raise "expected one edit" unless changes.size == 1

    line = "#{PATH}:#{changes.first + 1}"
    before, after = sources.map { |source| Dir.mktmpdir { |dir| run(dir, source) } }
    names = before.last(2).flat_map { _1.fetch("hypotheses") }.uniq
    raise "unrelated premises" unless names == ["H_line_preserves_types:#{line}"]

    eligible = matches(before.last(2)) - matches(before.first(2))
    confirmed = matches(after.first(2)) & eligible
    remaining = after.last(2).flat_map { _1.fetch("hypotheses") }.uniq
    delta = DerivedChanges.compare(before, after)
    raise "comparison disagrees" unless delta.fetch(:gained).map { _1[:key] + [_1[:type]] }.sort == confirmed.sort
    puts JSON.generate(line:, conditional: eligible, new_matches: confirmed, count: confirmed.size, remaining:)
    raise "unexpected change" unless confirmed.map { _1[2] }.sort == %w[label price] && remaining.empty?
  end
end

LineChange.experiment if $PROGRAM_NAME == __FILE__
