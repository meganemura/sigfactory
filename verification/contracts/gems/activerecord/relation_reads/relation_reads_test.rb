# frozen_string_literal: true

# What the contract gives the gem: each read of the relation, of the
# association relation, and of the collection, answered by the def that
# answers there, and the ones the model's own object hands on. It puts
# nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "relation_reads"

class RelationReadsTest < Minitest::Test
  include Contracts::ContractCase

  LISTS = %w[to_a to_ary records].freeze
  COUNTS = %w[count size length].freeze
  ASKS = %w[empty? any? none? one? many?].freeze
  MADE = %w[ActiveRecord_Relation ActiveRecord_AssociationRelation ActiveRecord_Associations_CollectionProxy].freeze

  def given = Contracts::RelationReads.gives.to_h { [_1.fetch(:method), _1] }

  def test_the_gem_gets_each_read_on_each_receiver
    expected = MADE.flat_map { |made| (LISTS + COUNTS + ASKS).map { "%{model}::#{made}##{_1}" } } + %w[count any? none? one? many?].map { "%{model}::<<self##{_1}" }
    assert_equal expected.sort, given.keys.sort
    assert(given.each_value.all? { _1.fetch(:expands) == "models" })
  end

  def test_copies_of_mutable_collection_records_depend_on_array_dup
    MADE.each do |made|
      LISTS.each do |name|
        row = given.fetch("%{model}::#{made}##{name}")
        assert_equal made.end_with?("CollectionProxy") && name != "records", row.fetch(:core, []).include?("Array#dup")
      end
    end
  end

  def test_each_read_gives_its_kind
    results = given.to_h { |method, row| [method, row.fetch(:type).split(" | ").map { _1[/-> (\S+)\z/, 1] }.uniq] }
    LISTS.each { |read| MADE.each { assert_equal ["::Array[::%{model}]"], results.fetch("%{model}::#{_1}##{read}") } }
    COUNTS.each { |read| MADE.each { assert_equal ["::Integer"], results.fetch("%{model}::#{_1}##{read}") } }
    ASKS.each { |read| MADE.each { assert_equal ["bool"], results.fetch("%{model}::#{_1}##{read}") } }
  end

  # The collection has defs of its own for some reads, and a type stands
  # on the def that answers.
  def test_the_collections_own_defs_answer_there
    proxy = "ActiveRecord::Associations::CollectionProxy"
    own = given.select { |method, row| method.include?("CollectionProxy") && row.fetch(:answered_by) == proxy }
    assert_equal(%w[empty? records size], own.keys.map { _1.split("#").last }.sort)
    own.each_value { |row| assert(row.fetch(:by).any? { _1.start_with?("#{proxy}#") }) }
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("relation_reads", text: "class ::Parcel\nend\n", sources: {}, seen: {})
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
