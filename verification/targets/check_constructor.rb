# frozen_string_literal: true

# Compare the last round with ConstructorWitness.lean and this pinned
# target's generated declaration. Reject missing observations, including
# a cached generation that never ran the filter.
require "json"
require "tmpdir"
require "open3"
require "fileutils"
require_relative "constructor_inventory"
require_relative "constructor_source"
require_relative "case_returns"
require_relative "join_returns"
require_relative "../metrics/constructor_method"

abort "choose a fresh report path" if ARGV[2] && File.exist?(ARGV[2])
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

all, where, digest = ConstructorMethod.inventory(app)
key = ConstructorMethod::KEY
args = slots.map { "#{_1}: #{type}" }.join(", ")
signature = "(#{args}) ?{ (?) -> untyped } -> void"
evidence = ConstructorMethod.evidence(trace, rows, all.fetch(key), signature)
abort "owner file" unless where.fetch(key).start_with?("sig/sigfactory/git_branchname_generator.rbs:")
text = File.read(File.join(app, "sig/sigfactory/git_branchname_generator.rbs"))
abort "owner declaration" unless text.lines.reject { _1.start_with?("#") }.first.chomp == "class #{owner}"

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
cases = CaseReturns.candidates(app, trace, all)
blocked = {}
if ARGV[3]
  probe = JSON.load_file(ARGV[3])
  abort "probe trace mismatch" unless probe.fetch("trace_sha256") == Digest::SHA256.file(ARGV[0]).hexdigest
  joins, blocked = JoinReturns.candidates(app, trace, all, probe)
  cases.merge!(joins)
end
Dir.mktmpdir do |dir|
  %w[Positionals NewBinding ConstructorWitness ArgumentBinding ConstructorInventory ConstructorPath ConstructorSource ConstructorMethod CaseReturns StringReturns JoinReturns].each do |name|
    FileUtils.cp(File.expand_path("../lean/#{name}.lean", __dir__), dir)
  end
  file = File.join(dir, "Observed.lean")
  observed = sites.map { |row| site(row[2], row[3]) }
  File.write(file, <<~LEAN)
    import ConstructorMethod
    import StringReturns
    import JoinReturns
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
    open Sigfactory.ConstructorMethod
    def measured : Evidence := #{evidence}
    theorem verifiedConstructor : Verified scanned dictionary resolved audit measured :=
      verified scanned dictionary resolved audit measured (by rfl) (by rfl) (by decide) (by rfl)
    #print axioms verifiedConstructor
    #{CaseReturns.lean(cases, all)}
  LEAN
  runner = File.expand_path("../../bin/lean-run", __dir__)
  log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
  proofs = ["verifiedConstructor"] + cases.keys.each_index.map { "verifiedResult#{_1}" }
  standard = %w[propext Classical.choice Quot.sound]
  accepted = proofs.all? do |name|
    next true if log.lines.any? { _1.chomp == "'#{name}' does not depend on any axioms" }
    dependencies = log[/^'#{name}' depends on axioms: \[([^\]]+)\]$/, 1]
    dependencies && (dependencies.split(", ") - standard).empty?
  end
  unless status.success? && accepted
    abort "Lean method proof failed or unexpected axioms: #{log}"
  end
end
revision = IO.popen(["git", "-C", __dir__, "rev-parse", "HEAD"], &:read).strip
document = ConstructorMethod.report(all, where, digest, trace, revision, cases)
if ARGV[3]
  document["join_probe_sha256"] = Digest::SHA256.file(ARGV[3]).hexdigest
  document["methods"].each do |row|
    reason = blocked[row["key"]]
    row["unmet"] = [reason] if reason
  end
  document["blocked_joins"] = blocked
end
File.open(ARGV[2], "wx") { |file| file.puts(JSON.generate(document)) } if ARGV[2]
puts "Verified #{([key] + cases.keys).join(", ")} (#{all.size} generated keys)"
