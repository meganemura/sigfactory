# frozen_string_literal: true

require "open3"
require "tmpdir"

def check(*args, **options)
  output, status = Open3.capture2e(*args, chdir: File.expand_path("../../lean", __dir__), **options)
  abort output unless status.success?
  output
end

driver = <<~LEAN
  open ArrayPredicate
  def steps : List Step :=
    let values := [Value.absent, .no, .yes, .other]
    values.map Step.give ++ values.map Step.escape

  def plans : Nat → List (List Step)
    | 0 => [[]]
    | n + 1 => steps.flatMap fun x => (plans n).map (x :: ·)

  def label : Value → String
    | .absent => "nil"
    | .no => "false"
    | .yes => "true"
    | .other => "token"

  #eval show IO Unit from do
    for n in [0:5] do
      for xs in plans n do
        let (v, visits) := noneOf xs
        IO.println (label v ++ " " ++ toString visits)
LEAN

expected = Dir.mktmpdir do |dir|
  base = "../experiments/array_predicates"
  check("lean", "-E", "hasSorry", "--root=#{base}", "-o", File.join(dir, "Fold.olean"), "#{base}/Fold.lean")
  source = File.read(File.join(__dir__, "NoneOf.lean")) + driver
  check({ "LEAN_PATH" => dir }, "lean", "-E", "hasSorry", "--stdin", stdin_data: source).lines.map(&:strip)
end

def observe(plan, method)
  visits = 0
  result = plan.public_send(method) do |escape, value|
    visits += 1
    break value if escape

    method == :all? ? (value ? false : true) : value
  end
  [result, visits]
end

steps = [false, true].product([nil, false, true, :token])
count = mismatches = 0
(0..4).each do |size|
  steps.repeated_permutation(size) do |plan|
    actual = observe(plan, :none?)
    result, visits = actual
    line = "#{result.nil? ? 'nil' : result} #{visits}"
    abort plan.inspect unless line == expected.fetch(count) && actual == observe(plan, :all?)

    any, seen = observe(plan, :any?)
    abort plan.inspect unless seen == visits
    mismatches += 1 unless result == !any
    count += 1
  end
end
abort "unexpected table size" unless expected.size == count
p plans: count, negated_any_differences: mismatches

# The transformation uses Ruby truthiness. A call to ! can be overridden.
token = Object.new
def token.! = true
abort "truthiness control failed" unless [token].all? { |v| !v } && ![token].none? { |v| v }
