# frozen_string_literal: true

require "test_helper"
require "hegel"
require "open3"
require "sigfactory/facts"
require "sigfactory/parameters"

# Parameters.takes? decides that a call the checker did not resolve reaches
# no method its written arguments cannot bind to. Ruby is the judge of that
# rule, so these tests ask the running Ruby: a def with the parameters, a
# call with the arguments, and whether it raised ArgumentError. The Lean
# model (verification/lean/ArgumentBinding.lean) proves its own copy of the
# check equal to the binding rule as written; the last test runs that copy
# on the same calls, so the rule as written is the rule Ruby runs.
class ArgumentBindingTest < Minitest::Test
  include Hegel::Syntax::Methods

  KEYWORDS = %w[k j z].freeze

  # A parameter list Ruby accepts: required, optional, rest, required after
  # the rest, then keywords or `**nil`.
  def parameter_list(tc)
    list = Array.new(tc.draw(integers(min_value: 0, max_value: 2))) { "a#{_1}" }
    list += Array.new(tc.draw(integers(min_value: 0, max_value: 2))) { "o#{_1} = 0" }
    rest = tc.draw(booleans)
    list << "*r" if rest
    list += Array.new(tc.draw(integers(min_value: 0, max_value: 1))) { "p#{_1}" } if rest
    case tc.draw(sampled_from(%i[none keywords nokey]))
    when :keywords
      KEYWORDS.first(2).each do |name|
        kind = tc.draw(sampled_from(%i[absent optional required]))
        list << "#{name}: 0" if kind == :optional
        list << "#{name}:" if kind == :required
      end
      list << "**o" if tc.draw(booleans)
    when :nokey
      list << "**nil"
    end
    list
  end

  def method_of(list)
    object = Object.new
    object.instance_eval("def m(#{list.join(", ")}) = nil", __FILE__, __LINE__)
    object.method(:m)
  end

  def binds_in_ruby?(method, positional, keywords)
    method.call(*Array.new(positional, 1), **keywords.to_h { [_1.to_sym, 1] })
    true
  rescue ArgumentError
    false
  end

  def takes?(method, positional, keywords)
    parameters = method.parameters.map { |kind, name| Sigfactory::Facts::Parameter.new(kind: kind.to_s, name: name&.to_s) }
    target = Sigfactory::Parameters::Method.new(owner: "::Probe", name: "initialize", parameters: parameters, callers: ["::Probe"], open: nil)
    call = Sigfactory::Parameters::Call.new(path: "probe.rb", line: 1, name: "new", kind: "untyped", receiver: "k", receiver_type: nil,
                                            reached: [], arguments: Array.new(positional) { ["int", "::Integer"] },
                                            keywords: keywords.to_h { [_1, "::Integer"] }, spread: nil)
    Sigfactory::Parameters.takes?(target, call)
  end

  def test_takes_is_what_ruby_binds
    Hegel.test(test_cases: 300, seed: 1524) do |tc|
      list = parameter_list(tc)
      positional = tc.draw(integers(min_value: 0, max_value: 5))
      keywords = KEYWORDS.select { tc.draw(booleans) }
      method = method_of(list)
      assert_equal binds_in_ruby?(method, positional, keywords), takes?(method, positional, keywords),
                   "def m(#{list.join(", ")}) called with #{positional} positional and keywords #{keywords}"
    end
  end

  def test_the_proved_check_is_what_ruby_binds
    skip "lean is not installed" unless system("lean", "--version", out: File::NULL, err: File::NULL)

    positionals = [[], ["a"], ["a", "b = 0"], ["a", "*r"], ["b = 0"], ["*r"], ["a", "b"], ["a", "b = 0", "*r", "c"]]
    keyword_lists = [[], ["k:"], ["k: 0"], ["**o"], ["k:", "**o"], ["**nil"], ["k: 0", "j:"], ["j:", "k:"]]
    calls = (0..4).flat_map { |n| [[], ["k"], ["j"], ["z"], %w[k j], %w[k z], %w[j k z]].map { [n, _1] } }
    lines = positionals.product(keyword_lists).flat_map do |positional_part, keyword_part|
      method = method_of(positional_part + keyword_part)
      encoded = method.parameters.map { |kind, name| %i[key keyreq].include?(kind) ? "#{kind}:#{KEYWORDS.index(name.to_s)}" : kind.to_s }.join(",")
      calls.map { |n, keywords| "#{encoded};#{n};#{keywords.map { KEYWORDS.index(_1) }.join(",")};#{binds_in_ruby?(method, n, keywords) ? 1 : 0}" }
    end
    Dir.mktmpdir do |dir|
      path = File.join(dir, "calls.txt")
      File.write(path, lines.join("\n") + "\n")
      runner = File.expand_path("../bin/lean-run", __dir__)
      model = File.expand_path("../verification/lean/ArgumentBindingMain.lean", __dir__)
      out, status = Open3.capture2e(runner, model, path)
      assert status.success?, out
      assert_includes out, "#{lines.size} pairs, 0 differ"
    end
  end
end
