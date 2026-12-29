# frozen_string_literal: true

require "rbs"
require "json"
require "open3"
require "tempfile"
require "hegel"
require_relative "../../lib/sigfactory/core/line_plan_builder"
require_relative "ivar_checker"
require_relative "../../lib/sigfactory/core/plan_reader"

module CompareDerived
  extend Hegel::Syntax::Methods
  extend self

  ROOT = File.expand_path("../..", __dir__)
  TYPES = %w[int str nil bool sym unknown].freeze

  def plans_for(source)
    translator = Sigfactory::Semantics::Translator.new
    program = translator.translate(source)
    checker = Sigfactory::Semantics::IvarChecker.new
    [checker.build_plan(program), checker.build_result_plan(program, translator: translator)]
  end

  def literal_class_plans
    [["/a/", "Regexp"], ["1.5", "Float"]].flat_map do |value, name|
      source = "class Cart; def price; #{value}; end; def add; @x = #{value}; end; end"
      plans = plans_for(source)
      answers = plans.map { Sigfactory::PlanReader.run(_1) }
      expected = [["nil | ::#{name}"], ["::#{name}", "::#{name}"]]
      raise "unexpected literal class answers" unless answers == expected
      answers.flatten.compact.each do |text|
        type = RBS::Parser.parse_type(text, require_eof: true)
        raise "literal class failed to round trip" unless type && type.to_s == text
      end
      plans
    end
  end

  def line_plans
    texts = {
      "cart.rb" => "class Cart; def price; 7; end; end\nunknown_call",
      "shop.rb" => "other_call; unknown_call"
    }
    translator = Sigfactory::Semantics::Translator.new
    program = translator.translate_files(texts.values)
    builder = Sigfactory::Semantics::LinePlanBuilder.new(texts)
    plan = builder.build_result_plan(program, translator:)
    names = plan.fetch("hypotheses")
    raise "expected two line premises" unless names.size == 2
    raise "missing conditional result" unless Sigfactory::PlanReader.run(plan).compact == ["::Integer"]

    missing = names.map { |name| plan.merge("hypotheses" => names - [name]) }
    missing.each do |damaged|
      raise "accepted without a premise" unless Sigfactory::PlanReader.run(damaged).compact.empty?
    end
    [plan, *missing]
  end

  def write_plans
    plans = ['"#{@x = :bad}"', ':"#{@x = :bad}"', '/#{@x = :bad}/'].flat_map do |literal|
      source = "class Cart; def add; @x = 1; #{literal}; @x; end; end"
      translator = Sigfactory::Semantics::Translator.new
      program = translator.translate(source)
      conditional = Sigfactory::Semantics::LinePlanBuilder.new({ "cart.rb" => source }).build_plan(program)
      raise "missed a write" unless Sigfactory::PlanReader.run(conditional) == ["nil | ::Integer | ::Symbol"]
      [plans_for(source).first, conditional.merge("hypotheses" => []), conditional]
    end
    ["false && 1", "true || 1", "case 1; when 1; :ok; else 2; end",
     "begin; :ok; ensure; 2; end", "-> { 1 }", "defined?(1)"].each do |rhs|
      plan = plans_for("class Cart; def add; @x = (#{rhs}); end; end").first
      raise "used last child as value" unless Sigfactory::PlanReader.run(plan) == [nil]
      plans << plan
    end
    plans
  end

  def default_plans
    ["def add(n = (@x = :bad)); 7; end", "def add(n: (@x = :bad)); 7; end",
     "def add; ->(n = (@x = :bad)) { n }; end",
     "def add; yield_to { |n = (@x = :bad)| n }; end; def yield_to; end"].map do |method|
      plan = plans_for("class Cart; def initialize; @x = 1; end; #{method}; end").first
      expected = ["nil | ::Integer | ::Symbol"]
      raise "missed a default write" unless Sigfactory::PlanReader.run(plan) == expected
      plan
    end
  end

  def read_plans
    prelude = "class Cart; N = 0; attr_writer :x; def x=(value); @x = :other; end;"
    { "@x = 1; @x" => "::Integer", "@x = nil; @x" => "nil",
      "@x = 1; @x = nil; @x" => "nil", "@x = :ok; @y" => "nil",
      "@x ||= 1; @x" => nil, "self.x = 1; @x" => "nil | ::Symbol | ::Integer",
      "nil&.x = 1.5" => nil, "@x = (nil&.x = 1)" => nil, "@x = 1.5; (@x = Cart)::N; @x" => nil,
      "self.x = 1" => "::Integer", "self.x = nil" => "nil", 'self.x = "s"' => "::String" }.flat_map do |body, expected|
      plans = plans_for("#{prelude} def read; #{body}; end; end")
      plan = plans.last
      answers = plan.fetch("queries").zip(Sigfactory::PlanReader.run(plan))
      reads = answers.select { |query, _| query.fetch("method") == "read" }
      raise "unexpected read" unless reads.map(&:last) == [expected]
      if body == "@x = 1; @x"
        raise "field lost nil" unless Sigfactory::PlanReader.run(plans.first) == ["nil | ::Symbol | ::Integer"]
      end
      plans
    end
  end

  def random_plans
    plans = []
    Hegel.test(test_cases: 100, seed: 7821) do |tc|
      100.times do
        type = tc.draw(sampled_from(TYPES))
        other = tc.draw(sampled_from(TYPES))
        n = tc.draw(integers(min_value: 0, max_value: 1_000_000))
        cart = "Cart#{n}"
        rhs = { "tag" => "lit", "ty" => type }
        leaf = { "tag" => "lit", "ty" => other }
        gamma = tc.draw(booleans) ? ["H_checker_site"] : []
        rhs = case tc.draw(integers(min_value: 0, max_value: 4))
              when 0 then { "tag" => "seq", "exprs" => [leaf, rhs] }
              when 1 then { "tag" => "given", "ty" => other, "inner" => rhs, "site" => n.to_s }
              when 2 then { "tag" => "havoc", "reason" => "unknown" }
              when 3 then { "tag" => "branch", "cond" => leaf, "then" => rhs, "else" => leaf }
              else rhs
              end
        body = { "tag" => "ivar_write", "name" => "@count", "rhs" => rhs }
        methods = [{ "name" => "add", "body" => body }, { "name" => "price", "body" => leaf }]
        query = { "klass" => cart, "canon" => cart }
        base = {
          "program" => { "classes" => [{ "name" => cart, "methods" => methods }], "top_level" => [] },
          "hypotheses" => gamma, "reach" => { cart => [cart, "Object", "Kernel", "BasicObject"] }
        }
        plans << base.merge("rule" => "ivar", "queries" => [query.merge("ivar" => "@count")])
        plans << base.merge("rule" => "result", "queries" => [query.merge("method" => "price")])
      end
    end
    raise "insufficient Hegel cases" unless plans.size >= 20_000
    plans
  end

  def lean_answers(plans)
    Tempfile.create(["derive", ".json"]) do |file|
      file.write(JSON.generate(plans))
      file.flush
      out, err, result = Open3.capture3({ "DERIVE_BATCH" => file.path },
        "bin/lean-run", "--check", "verification/lean/DeriveBatch.lean", chdir: ROOT)
      raise err + out unless result.success?
      JSON.parse(out.lines.fetch(-1).delete_prefix("ANSWERS "))
    end
  end

  def compare(label, plans)
    total = 0
    accepted = 0
    mismatches = 0
    plans.each_slice(2000) do |batch|
      expected = lean_answers(batch)
      raise "missing plans" unless expected.size == batch.size
      batch.zip(expected).each do |plan, answers|
        actual = Sigfactory::PlanReader.run(plan)
        raise "missing answers" unless actual.length == answers.length
        total += answers.size
        accepted += answers.compact.size
        mismatches += answers.zip(actual).count { |a, b| a != b }
      end
    end
    puts JSON.generate(label:, plans: plans.size, total:, accepted:, mismatches:)
    raise "Lean and Ruby disagree" unless mismatches.zero?
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  shop = Dir.glob("#{CompareDerived::ROOT}/test/fixture/shop/app/**/*.rb").sort.map { File.read(_1) }.join("\n")
  CompareDerived.compare("Shop", CompareDerived.plans_for(shop))
  CompareDerived.compare("Line premises", CompareDerived.line_plans)
  CompareDerived.compare("Write values", CompareDerived.write_plans)
  CompareDerived.compare("Optional parameters", CompareDerived.default_plans)
  CompareDerived.compare("Read after write", CompareDerived.read_plans)
  CompareDerived.compare("Literal classes", CompareDerived.literal_class_plans)
  CompareDerived.compare("Hegel", CompareDerived.random_plans)
  expressions = ["@count = 1", "@count = if true; 1; else; 2; end", "@count = if true; 1; else; nil; end"]
  plans = expressions.flat_map do |expr|
    CompareDerived.plans_for("class Cart; def price; #{expr}; end; end")
  end
  CompareDerived.compare("Assignment", plans)
  answers = plans.map { Sigfactory::PlanReader.run(_1) }
  expected = [["nil | ::Integer"], ["::Integer"], ["nil | ::Integer"], [nil], [nil], [nil]]
  raise "unexpected assignment answers: #{answers.inspect}" unless answers == expected
end
