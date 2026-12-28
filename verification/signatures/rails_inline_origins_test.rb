# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../lib/sigfactory"
require_relative "rails_inline_origins"

class RailsInlineOriginsTest < Minitest::Test
  def setup
    @contracts = Sigfactory::Contracts.shipped
    @rows = RailsInlineOrigins.report(@contracts)
    @first = @rows.fetch(0)
    @contract = @contracts.find { _1.name == @first.fetch(:contract) }
  end

  def test_can_omit_the_reviewed_results_without_mutating_the_shipped_contracts
    names = @contracts.map(&:name)
    omitted = @rows.map { _1.fetch(:contract) }
    assert_includes omitted, "activesupport/made_texts: String#pluralize"
    assert_equal names - omitted, RailsInlineOrigins.without(@contracts).map(&:name)
    assert_equal names, Sigfactory::Contracts.shipped.map(&:name)
    assert_equal @contract.typed.first.type, @first.fetch(:shipped)
    @rows.each { assert_match(/\A[0-9a-f]{40}\z/, _1.fetch(:commit)) }
  end

  def test_a_missing_repeated_or_shared_contract_needs_review
    assert_raises(KeyError) { RailsInlineOrigins.without(@contracts - [@contract]) }
    assert_raises(ArgumentError) { RailsInlineOrigins.without(@contracts + [@contract]) }
    changed = @contract.with(typed: @contract.typed * 2)
    assert_raises(ArgumentError) { RailsInlineOrigins.without(@contracts - [@contract] + [changed]) }
  end

  Snapshot = Data.define(:sha, :inventory)

  def test_locations_need_an_unambiguous_public_annotation_on_the_pinned_commit
    entry = {key: @first.fetch(:source), path: "lib/example.rb", line: 7, types: ["() -> String"], visibility: :public, invalid: []}
    snapshot = Snapshot.new(@first.fetch(:commit), [entry])
    found = RailsInlineOrigins.locate([@first], snapshot)
    assert_equal [@first.merge(entry.slice(:path, :line, :types))], found
    assert_equal [@first], RailsInlineOrigins.locate([@first], snapshot.with(sha: "other"))
    assert_raises(KeyError) { RailsInlineOrigins.locate([@first], snapshot.with(inventory: [])) }
    [[entry, entry], [entry.merge(visibility: :private)], [entry.merge(invalid: ["bad"])]].each do |bad|
      assert_raises(ArgumentError) { RailsInlineOrigins.locate([@first], snapshot.with(inventory: bad)) }
    end
  end

  Revision = Data.define(:sha, :rows, :constants) do
    def inventory = rows.reject { _1[:types].empty? }
  end

  def revision(sha, text)
    constants = {}
    rows = RailsInline::Source.new(text, "example/lib/string.rb", local_calls: true, constants:).rows
    Revision.new(sha, rows, constants)
  end

  ORIGINAL = <<~RUBY
    class String
      COUNT = 2
      #: () -> String
      def pluralize = suffix * COUNT
      def suffix = "s"
    end
  RUBY

  def comparison(text, original: ORIGINAL)
    source = revision(@first.fetch(:commit), original)
    rows = RailsInlineOrigins.locate([@first], source)
    RailsInlineOrigins.compare(rows, source, revision("target", text)).first.fetch(:comparison)
  end

  def test_a_body_change_is_visible_even_if_the_annotation_is_identical
    result = comparison(ORIGINAL.sub("suffix * COUNT", "self"))
    assert_equal :changed, result[:body]
    assert_equal :same, result[:annotation]
    assert_equal "target", result[:commit]
    refute result.key?(:local_calls)
    assert_equal :visibility, comparison(ORIGINAL.sub("  COUNT", "  private\n  COUNT"))[:body]
  end

  def test_changed_invalid_and_removed_annotations_do_not_hide_a_matching_definition
    {"#: () -> String?" => :changed, "#: () ->" => :invalid, "" => :unannotated}.each do |comment, status|
      result = comparison(ORIGINAL.sub("#: () -> String", comment))
      assert_equal :same, result[:body]
      assert_equal status, result[:annotation]
    end
  end

  def test_missing_and_repeated_definitions_do_not_count_as_matches
    missing = comparison("")
    assert_equal :absent, missing[:body]
    assert_equal :absent, missing[:annotation]
    repeated = ORIGINAL + "class String; def pluralize = self; end"
    assert_equal :ambiguous, comparison(repeated)[:body]
    assert_equal :ambiguous, comparison(repeated)[:annotation]
    assert_equal :ambiguous, comparison(ORIGINAL, original: repeated)[:body]
  end

  def test_a_matching_definition_can_read_a_changed_constant_and_call_a_changed_helper
    result = comparison(ORIGINAL.sub("2", "3").sub('"s"', '"es"'))
    assert_equal :same, result[:body]
    assert_equal :same, result[:annotation]
    assert_equal [{key: "String#suffix", depth: 1, status: :changed}], result[:local_calls]
    assert_equal [:changed], result[:local_constants].map { _1[:status] }
  end
end
