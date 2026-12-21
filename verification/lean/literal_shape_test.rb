# frozen_string_literal: true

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
lines = ["import LiteralShape", "open Sigfactory.LiteralShape Sigfactory.NeverBlank"]
cases << [File.read(ARGV.fetch(0)), nil] unless ARGV.empty?
cases.each_with_index do |(text, expected), index|
  w = Contracts::Written.new(text)
  lines << "def written#{index} : Owner → List Decl × List Decl"
  rows = contract::OWNERS.map do |owner, tag|
    declarations = %w[blank? present?].map do |name|
      entries = w.methods(owner, name).map do |m|
        types = m.overloads.map { _1.method_type.to_s }.map { ["() -> true", "() -> false"].include?(_1) ? _1 : "other" }
        "⟨#{m.kind == :instance}, #{m.overloading?}, #{types.inspect}⟩"
      end
      "[#{entries.join(', ')}]"
    end
    lines << "  | #{tag} => (#{declarations.join(', ')})"
    values = %w[blank? present?].map { w.returns(owner, _1) }.map { %w[true false].include?(_1) ? _1 : "other" }
    "(#{tag}, (false, true), (#{values.map(&:inspect).join(', ')}))"
  end
  expr = "check [#{rows.join(', ')}] written#{index}"
  lines << (expected.nil? ? "#eval #{expr}" : "#guard #{expr} == #{expected}")
end
Dir.mktmpdir do |dir|
  FileUtils.cp(File.join(__dir__, "../contracts/gems/activesupport/never_blank/NeverBlank.lean"), dir)
  FileUtils.cp(File.join(__dir__, "LiteralShape.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
