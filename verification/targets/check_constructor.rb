# frozen_string_literal: true

# Compare the last round with ConstructorWitness.lean and this pinned
# target's generated declaration. Reject missing observations, including
# a cached generation that never ran the filter.
require "json"
require "tmpdir"
require "fileutils"

trace = JSON.load_file(ARGV.fetch(0))
app = ARGV.fetch(1)
owner = "::GitBranchnameGenerator"
slots = %w[username doc_path]
type = "::String | nil"
abort "open construction" unless trace.fetch("open").nil?
abort "parameters" unless trace.fetch("parameters") == slots.map { ["keyreq", _1] }
sites = trace.fetch("filtered").sort
locations = [
  ["app/controllers/repo_subscriptions_controller.rb", 36],
  ["app/models/repo.rb", 73],
  ["lib/docs_doctor/loader.rb", 16],
  ["lib/docs_doctor/task.rb", 5]
]
abort "unresolved inventory" unless sites.map { _1.take(2) } == locations
abort "unsafe exclusion" unless sites.all? { _1.drop(4) == [nil, false] }
inputs = slots.to_h { [_1, "(#{type})"] }
expected = ["app/controllers/doc_methods_controller.rb", 12, 0, inputs, nil]
abort "resolved inventory or source types" unless trace.fetch("reached") == [expected]
rows = slots.map do |slot|
  { "owner" => owner, "method" => "initialize", "parameter" => slot, "type" => type, "reason" => nil }
end
abort "decisions" unless trace.fetch("decisions") == rows
saved = JSON.load_file(File.join(app, ".sigfactory/results.json")).fetch("parameters")
abort "settled decisions" unless saved.select { _1["owner"] == owner && _1["method"] == "initialize" } == rows

# Exact text pins owner, both required keywords, block and result. Do not
# infer uniqueness across other files from this single-file comparison.
text = File.read(File.join(app, "sig/sigfactory/git_branchname_generator.rbs"))
args = slots.map { "#{_1}: #{type}" }.join(", ")
signature = "  def initialize: (#{args}) ?{ (?) -> untyped } -> void"
body = text.lines(chomp: true).reject { _1.start_with?("#") }
abort "emission" unless body == [
  "class #{owner}", "  @doc_path: #{type}", "  @username: #{type}",
  "  def branchname: () ?{ (?) -> untyped } -> ::String", signature, "end"
]

def site(n, keys)
  abort "unexpected shape" unless n.is_a?(Integer) && n >= 0 && keys.all? { /\A[a-z_]+\z/.match?(_1) }
  "⟨#{n}, #{keys.inspect}, false⟩"
end

Dir.mktmpdir do |dir|
  %w[Positionals NewBinding ConstructorWitness].each do |name|
    FileUtils.cp(File.expand_path("../lean/#{name}.lean", __dir__), dir)
  end
  file = File.join(dir, "Observed.lean")
  observed = sites.map { |row| site(row[2], row[3]) }
  File.write(file, <<~LEAN)
    import ConstructorWitness
    open Sigfactory.ConstructorWitness
    example : caller = #{site(expected[2], inputs.keys)} := rfl
    example : other = [#{observed.join(", ")}] := rfl
    example : pos = ⟨0, 0, false, 0⟩ := rfl
    example : kw = .named #{slots.inspect} [] false := rfl
    #print axioms Sigfactory.ConstructorWitness.inputs
  LEAN
  runner = File.expand_path("../../bin/lean-run", __dir__)
  abort "Lean inventory mismatch" unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
end
puts "Constructor inputs agree under the supplied inventory and source types"
