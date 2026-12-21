# frozen_string_literal: true

require "minitest/autorun"
require_relative "behavioral_diff"

class BehavioralDiffTest < Minitest::Test
  Diff = VerifiedChanges::BehavioralDiff

  def test_checked_witnesses_against_fixed_ruby_examples
    snapshots = %w[before after].map { File.read(File.join(__dir__, "examples", "#{_1}.rb")) }
    # Only the two fixed test fixtures run in Ruby, never the CLI inputs.
    instances = snapshots.map do |source|
      mod = Module.new
      mod.module_eval(source)
      mod.const_get(:Preference, false).new
    end
    result = Diff.compare(*snapshots)
    assert_equal %i[flag missing publish], result[:review].map { _1[:method] }
    assert_equal %i[changed preserved changed unknown], result[:rows].map { _1[:verdict] }
    result[:rows].first(3).each do |row|
      expected = Diff::DOMAIN.filter_map do |x|
        a, b = instances.map { _1.public_send(row[:method], x) }
        { input: x, before: a, after: b } unless a == b
      end
      assert_equal expected, row[:witnesses]
    end
  end

  def test_unchecked_cases_stay_visible
    result = Diff.compare(<<~OLD, <<~NEW)
      class Sample
        def flag(x) = x
        def maybe(x) = flag(x)
        def deleted(x) = nil
        def recur(x) = recur(x)
      end
    OLD
      class Sample
        def flag(x) = x&.nil?
        def maybe(x) = flag(x)
        def recur(x) = recur(x)
        def added(x) = x
      end
    NEW
    assert_equal [:unknown] * 5, result[:review].map { _1[:verdict] }
    assert_equal :unknown, Diff.compare("class", "class")[:review].first[:verdict]
  end

  def test_false_is_distinct_from_nil_in_short_circuit
    report = Diff.compare("class A; def f(x) = x && true; end", "class A; def f(x) = !!x; end")
    assert_equal [{ input: nil, before: nil, after: false }], report[:review].first[:witnesses]
  end

  def test_contract_restricts_only_the_entry
    before = "class A; def f(x) = x; def g = f(nil); def h = g; end"
    after = before.sub("= x;", "= x || false;")
    rbs = "class A\n def f: (bool) -> bool\n def g: () -> bool?\n def h: () -> bool?\nend"
    rows = Diff.compare(before, after, rbs, rbs).fetch(:rows)
    assert_equal %i[boolean zero zero], rows.map { _1[:domain] }
    assert_equal %i[preserved changed changed], rows.map { _1[:verdict] }
    assert_equal [{ arguments: [], before: nil, after: false }], rows.last[:witnesses]
    nullable = rbs.sub("(bool)", "(bool?)")
    assert_equal [{ input: nil, before: nil, after: false }],
                 Diff.compare(before, after, nullable, nullable)[:rows].first[:witnesses]
    assert_equal :unknown, Diff.compare(before, after, rbs, nullable)[:rows].first[:verdict]
  end

  def test_contract_and_call_failures_are_visible
    src = "class A; def f(x) = x; def g = f(); def h = nil; def wrong = h(nil); end"
    assert_equal %i[g wrong], Diff.compare(src, src)[:review].map { _1[:method] }
    assert_equal :unknown, Diff.compare(src, src.sub("f(x) = x", "f = nil"))[:rows].first[:verdict]
    rbs = "class A\n def f: (bool) -> bool\nend"
    ["String", "?bool", "bool, **untyped", ""].each do |inputs|
      invalid = rbs.sub("(bool)", "(#{inputs})")
      assert_equal :unknown, Diff.compare(src, src, invalid, invalid)[:rows].first[:verdict]
    end
    assert_equal :unknown, Diff.compare(src, src, rbs, "class")[:review].first[:verdict]
    assert_equal :unknown, Diff.compare(src, src, rbs)[:review].first[:verdict]
  end

  def test_partial_review_retains_context_and_unsupported_rows
    src = "class X::A < Base; include M; def ok = true; def f = ok; def log = puts(42); end"
    edited = src.sub("include M", "prepend N").sub("= true", "= !false")
    assert_equal :unknown, Diff.compare(src, edited)[:review].first[:verdict]
    result = Diff.compare(src, edited, partial: true)
    assert_equal %i[preserved preserved unknown unknown], result.fetch(:rows).map { _1[:verdict] }
    assert_equal [:log, nil], result[:review].map { _1[:method] }
    assert_match(/surrounding/, result[:review].last[:reason])
    changed = Diff.compare(src, src.sub("= true", "= false"), partial: true)
    assert_equal %i[changed changed unknown unknown], changed[:review].map { _1[:verdict] }
  end

  def test_partial_owner_ambiguity
    src = "module X::A; def ok = true; end"
    [src.sub("X::", "Y::"), src.sub("module", "class"), src + "; " + src,
     src.sub("; end", "; def ok = false; end")].each do |edited|
      result = Diff.compare(src, edited, partial: true)
      refute result.key?(:rows)
      assert_equal :unknown, result[:review].first[:verdict]
    end
  end

  def test_implicit_nil_and_branch_order_against_ruby
    before = <<~RUBY
      class Decision
        def empty; end
        def f(x) = (true if x)
        def g(x) = (unless x then false else true end)
        def h(x) = (if x then true elsif x.nil? then nil else false end)
        def opaque(x) = (x ? external : nil)
      end
    RUBY
    after = <<~RUBY
      class Decision
        def empty = nil
        def f(x) = !!x
        def g(x) = (x ? true : false)
        def h(x) = x
        def opaque(x) = nil
      end
    RUBY
    rows = Diff.compare(before, after).fetch(:rows)
    assert_equal %i[preserved changed preserved preserved unknown], rows.map { _1[:verdict] }
    examples = [before, after].map do |src|
      mod = Module.new
      mod.module_eval(src)
      mod.const_get(:Decision).new
    end
    examples.each { |obj| assert_nil obj.empty }
    rows[1..3].each do |row|
      expected = Diff::DOMAIN.filter_map do |x|
        a, b = examples.map { _1.public_send(row[:method], x) }
        { input: x, before: a, after: b } unless a == b
      end
      assert_equal expected, row[:witnesses]
    end
  end

  def test_first_return_including_nil_stops_evaluation
    before = "class G; def f(x); return if x.nil?; return false unless x; return true; end; end"
    after = before.sub("return if x.nil?;", "")
    result = Diff.compare(before, after)
    assert_equal [{ input: nil, before: nil, after: false }], result[:review].first[:witnesses]
    [before, after].each do |src|
      mod = Module.new
      mod.module_eval(src)
      object = mod.const_get(:G).new
      term = Diff.new(src).method_expr(:f)
      assert_equal Diff::DOMAIN.map { object.f(_1) }, Diff::DOMAIN.map { Diff.run(term, _1) }
    end
  end

  def test_guard_cannot_hide_effects_or_nonlocal_returns
    src = <<~RUBY
      class G
        def a(x); log; return true if x; false; end
        def b(x); if x then return true else log end; false; end
        def c(x); return true, false if x; false; end
        def d(x); return true if x; external; end
        def e(x); (return true if x); false; end
      end
    RUBY
    assert_equal [:unknown] * 5, Diff.compare(src, src)[:review].map { _1[:verdict] }
  end

  def test_rails_predicates_require_explicit_contract
    src = <<~RUBY
      class Flag
        def f(x); return false if x.blank?; true; end
        def g(x) = f(x).present?
        def h(x) = x.presence
        def unknown(x) = missing.present?
        def text = " ".blank?
        def safe(x) = x&.blank?
      end
    RUBY
    edited = src.sub("x.blank?", "!x").sub("f(x).present?", "!!x").sub("x.presence", "x")
    assert_equal 6, Diff.compare(src, edited)[:review].size
    result = Diff.compare(src, edited, rails: true)
    assert_match(/Active Support/, result[:scope])
    assert_equal %i[preserved preserved changed unknown unknown unknown], result[:rows].map { _1[:verdict] }
    assert_equal [{ input: false, before: nil, after: false }], result[:review].first[:witnesses]
  end
end
