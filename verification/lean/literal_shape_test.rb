# frozen_string_literal: true

require "json"
require_relative "literal_visibility"
require "tmpdir"
require "fileutils"
require_relative "../contracts/gems/activesupport/never_blank/never_blank"

contract = Contracts::NeverBlank
base = contract::FILES.keys.map { "class #{_1}\n def blank?: () -> false\n def present?: () -> true\nend\n" }.join
variants = ["self.blank?: () -> false", "blank?: (Integer) -> false",
            "blank?: () -> false | ...", "blank?: () { () -> void } -> false",
            "blank?: () -> false | (String) -> false", "blank?: () -> bool"]
cases = [[base, true]] + variants.map { [base.sub("blank?: () -> false", _1), false] }
cases << [base + "class Time\n def blank?: () -> false\nend\n", false]
cases << [base.sub("def blank?", "private def blank?"), false]
cases << [base.sub("def blank?", "private\n def blank?"), false]
cases << [base.sub("def blank?", "private\n public def blank?"), false]
cases << [base.sub("def blank?", "private\n public\n def blank?"), true]
cases << [base.sub("def blank?", "private\nend\nclass Numeric\n def blank?"), true]
inherited = base.sub("class Numeric\n def blank?: () -> false", "class Numeric < Parent")
cases << ["class Parent\n def blank?: () -> false\nend\n" + inherited, false]
shadow = "module Shadow\n private def blank?: () -> false\nend\n"
cases << [shadow + base.sub("class Numeric", "class Numeric\n prepend Shadow"), false]
wrapped = base.sub("class Numeric", "class Numeric\n prepend ::Shadow")
cases << [shadow + wrapped, false]
cases << [shadow.sub("blank?", "unrelated") + wrapped, true]
cases << [shadow.sub("blank?", "present?") + wrapped, false]
cases << [wrapped, false]
cases << ["module Shadow\n include Other\nend\n" + wrapped, false]
cases << ["module Shadow\nend\n" + shadow + wrapped, false]
cases << ["module Extra\nend\n" + shadow + wrapped.sub("prepend ::Shadow", "prepend ::Shadow\n prepend ::Extra"), false]
lines = ["import LiteralShape", "open Sigfactory.LiteralShape Sigfactory.NeverBlank"]
cases = cases.map { |text, expected| [text, expected, contract::GAVE] }
cases << [base, false, contract::GAVE.except("Time")]
cases << [base, false, contract::GAVE.merge("Date" => [true, true])]
unless ARGV.empty?
  abort "usage: literal_shape_test.rb [report.json [signature.rbs]]" unless (1..2).cover?(ARGV.size)
  observed = JSON.parse(File.read(ARGV.first)).fetch("observations").fetch("gave")
  raise "unexpected owners" unless observed.is_a?(Hash) && (observed.keys - contract::OWNERS.keys).empty?
  cases << [ARGV[1] ? File.read(ARGV[1]) : base, true, observed]
end
cases.each_with_index do |(text, expected, observed), index|
  visibility = LiteralVisibility.index(text)
  w = Contracts::Written.new(text)
  lines << "def written#{index} : Owner → List Decl × List Decl"
  rows = contract::OWNERS.filter_map do |owner, tag|
    declarations = %w[blank? present?].map do |name|
      path = LiteralVisibility.path(text, w, owner, name)
      entries = w.methods(owner, name).map do |m|
        types = m.overloads.map { _1.method_type.to_s }.map { ["() -> true", "() -> false"].include?(_1) ? _1 : "other" }
        "⟨#{m.kind == :instance}, #{visibility.fetch(m.location.start_pos)}, reachesLocal [#{path.join(", ")}], #{m.overloading?}, #{types.inspect}⟩"
      end
      "[#{entries.join(', ')}]"
    end
    lines << "  | #{tag} => (#{declarations.join(', ')})"
    next unless observed.key?(owner)
    pair = observed.fetch(owner)
    raise "invalid pair" unless pair.is_a?(Array) && pair.size == 2 && pair.all? { _1.equal?(true) || _1.equal?(false) }
    values = %w[blank? present?].map { w.returns(owner, _1) }.map { %w[true false].include?(_1) ? _1 : "other" }
    "(#{tag}, (#{pair.join(', ')}), (#{values.map(&:inspect).join(', ')}))"
  end
  expr = "check [#{rows.join(', ')}] written#{index}"
  lines << "#guard #{expr} == #{expected}"
end
Dir.mktmpdir do |dir|
  FileUtils.cp(File.join(__dir__, "../contracts/gems/activesupport/never_blank/NeverBlank.lean"), dir)
  FileUtils.cp(File.join(__dir__, "LiteralShape.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
