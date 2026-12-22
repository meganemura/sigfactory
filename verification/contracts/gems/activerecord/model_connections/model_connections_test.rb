# frozen_string_literal: true

# What the contract gives the gem: the class the booted app fills in, on
# both ways to ask. It puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "model_connections"

class ModelConnectionsTest < Minitest::Test
  include Contracts::ContractCase

  def given = Contracts::ModelConnections.gives

  def test_both_give_the_adapter_the_app_names
    assert_equal %w[connection lease_connection], given.map { _1.fetch(:method).split("#").last }
    assert_equal ["() -> ::%{connection}"], given.map { _1.fetch(:type) }.uniq
    assert_equal ["connection_adapter"], given.map { _1.fetch(:expands) }.uniq
  end

  # The pool's own method of the name never runs: the query cache's is ahead.
  def test_the_checkout_stands_on_the_method_that_runs
    given.each do |row|
      assert_includes row.fetch(:by), "ActiveRecord::ConnectionAdapters::QueryCache::ConnectionPoolConfiguration#checkout_and_verify"
      refute_includes row.fetch(:by), "ActiveRecord::ConnectionAdapters::ConnectionPool#checkout_and_verify"
    end
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("model_connections", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::ModelConnections::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
