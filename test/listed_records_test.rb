# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/doubts/listed_records"

# Which calls that make a record may give a list of them, for all the checker
# says of what they are given. test/probes/create-unsaved holds each to Rails.
class ListedRecordsTest < Minitest::Test
  def call(name, reached, *arguments, node: "lvar", spread: nil, keywords: {})
    Sigfactory::Parameters::Call.new(path: "box.rb", line: 2, name:, kind: "typed", receiver: nil, receiver_type: nil, reached: [reached], arguments: arguments.map { [node, _1] }, keywords:, spread:)
  end

  def wrong?(...) = !Sigfactory::ListedRecords.wrong([call(...)], Set["::Coupon"], {}, given: ->(_) { false }).empty?

  def test_what_may_be_a_list
    %w[create create! build first_or_create first_or_create! first_or_initialize].each { |name| assert wrong?(name, "::Coupon.#{name}", "untyped"), name }
    ["::Array[untyped]", "[::Hash[::Symbol, ::String]]", "(::Array[::String] | nil)", "top"].each { |type| assert wrong?("create", "::Coupon.create", type), type }
    assert wrong?("create", "::Coupon.create", spread: "a splat")
    assert wrong?("new", "::Coupon::ActiveRecord_Relation#new", "untyped")
    assert wrong?("build", "::Coupon::ActiveRecord_Associations_CollectionProxy#build", "untyped")
  end

  def test_what_makes_one_record
    refute wrong?("create", "::Coupon.create")
    refute wrong?("create", "::Coupon.create", keywords: { "code" => "untyped" })
    refute wrong?("create", "::Coupon.create", spread: "a keyword splat")
    refute wrong?("create", "::Coupon.create", "{ code: untyped }", node: "hash")
    refute wrong?("create", "::Coupon.create", "::ActionController::Parameters")
    # `new` on a class raises for an Array.
    refute wrong?("new", "::Coupon.new", "untyped")
    refute wrong?("create", "::Shelf.create", "untyped")
    refute wrong?("create", "::Shelf#create", "untyped")
  end

  def merging?(line, given: [])
    !Sigfactory::ListedRecords.wrong([call("create", "::Coupon.create", "untyped", node: "send")], Set["::Coupon"], { "box.rb" => "def make(attributes, other)\n  #{line}\nend\n" }, given: ->(name) { given.include?(name) }).empty?
  end

  def test_a_hash_merged_into_the_attributes_is_no_list
    ["create(attributes.merge(code: 1))", "create attributes.merge({ code: 1 })", "Coupon.create(attributes.reverse_merge(code: 1))", "create(attributes.with_defaults(code: 1, **other))", "create(attributes.merge!(code: 1))"].each { |line| refute merging?(line), line }
    ["create(attributes)", "create(attributes.merge(other))", "create(attributes&.merge(code: 1))", "create(merge(code: 1))", "create(attributes.push(code: 1))", "create(*attributes.merge(code: 1))",
     "create(attributes.merge(code: 1).to_a)", "create(attributes.merge(code: 1)); create(other)", "create(attributes.merge(other, code: 1))"].each { |line| assert merging?(line), line }
    assert merging?("create(attributes.merge(code: 1))", given: ["merge"])
  end
end
