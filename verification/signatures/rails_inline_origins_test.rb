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
end
