# frozen_string_literal: true

# Compare the last round with ConstructorWitness.lean and this pinned
# target's generated declaration. Reject missing observations, including
# a cached generation that never ran the filter.
require "json"
require "tmpdir"
require "fileutils"
require_relative "constructor_inventory"
require_relative "constructor_source"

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

inventory, events = ConstructorInventory.read(app)
ConstructorSource.check(app)
target = [*expected.take(3), inputs.keys]
([target] + sites.map { _1.take(4) }).each do |row|
  abort "trace and source disagree at #{row.take(2)}" unless inventory.count(row) == 1
end
names = slots | inventory.flat_map(&:last)
located = inventory.each_with_index.map { |row, i| "⟨#{i}, #{site(row[2], row[3])}⟩" }
Dir.mktmpdir do |dir|
  %w[Positionals NewBinding ConstructorWitness ArgumentBinding ConstructorInventory ConstructorPath ConstructorSource].each do |name|
    FileUtils.cp(File.expand_path("../lean/#{name}.lean", __dir__), dir)
  end
  file = File.join(dir, "Observed.lean")
  observed = sites.map { |row| site(row[2], row[3]) }
  File.write(file, <<~LEAN)
    import ConstructorSource
    open Sigfactory.ConstructorWitness Sigfactory.ConstructorInventory Sigfactory.ConstructorPath
    example : caller = #{site(expected[2], inputs.keys)} := rfl
    example : other = [#{observed.join(", ")}] := rfl
    example : pos = ⟨0, 0, false, 0⟩ := rfl
    example : kw = .named #{slots.inspect} [] false := rfl
    def scanned : List Located := [#{located.join(", ")}]
    def dictionary : List String := #{names.inspect}
    def resolved : Located := #{located.fetch(inventory.index(target))}
    def audit : List Event := [#{events.join(", ")}]
    open Sigfactory.ConstructorSource
    theorem fromSource (rewrite : Frame Value → Frame Value)
        (values : Located → Value × Value) (present : Bool) (github pathCell : Cell)
        (normal : arguments present github pathCell = some (values resolved))
        (c : Located) (hc : c ∈ scanned) (f : Frame Value)
        (path : audit.foldl (transfer rewrite)
          ⟨encode dictionary c, (values c).1, (values c).2⟩ = f)
        {S : Type} (body : S → S) (before after : S)
        (ran : ArgumentBinding.callStep params f.shape body before = .ran after) :
        c = resolved ∧ nullable f.username ∧ nullable f.docPath :=
      selectedInputs scanned dictionary resolved (by rfl) (by rfl) audit (by decide)
        rewrite nullable values (bounds present github pathCell _ normal) c hc f path body before after ran
    #print axioms fromSource
  LEAN
  runner = File.expand_path("../../bin/lean-run", __dir__)
  abort "Lean inventory mismatch" unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
end
puts "Both binding models retain one of #{inventory.size} explicit new sites under ordinary construction"
