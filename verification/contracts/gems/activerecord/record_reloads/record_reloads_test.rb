# frozen_string_literal: true

# What the contract gives the gem: reload on each module that defines it,
# each giving the record. It puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "record_reloads"

class RecordReloadsTest < Minitest::Test
  include Contracts::ContractCase

  def test_the_gem_gets_the_record_itself
    assert_equal Contracts::RecordReloads::CHAIN.map { [_1, "(?untyped) -> self"] },
      Contracts::RecordReloads.gives.map { _1.values_at(:method, :type) }
  end

  # A module that answers ahead of Persistence's takes its type, and every
  # other one falls with it.
  def test_each_reload_stands_on_the_last_one
    reloads = Contracts::RecordReloads.gives
    reloads.each { assert_equal "ActiveRecord::Persistence#reload", _1[:by].last }
    reloads.first(4).each { assert_equal _1[:method], _1[:by].first }
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("record_reloads", text: "class ::Parcel\nend\n", sources: {}, seen: { gave: Contracts::RecordReloads::SEEN })
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
