# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/doubts/listed_records"

# Which calls that make a record may give a list of them, for all the checker
# says of what they are given. test/probes/create-unsaved holds each to Rails.
class ListedRecordsTest < Minitest::Test
  def call(name, reached, *arguments, node: "lvar", spread: nil, keywords: {})
    Sigfactory::Parameters::Call.new(path: "box.rb", line: 2, name:, kind: "typed", receiver: nil, receiver_type: nil, reached: [reached], arguments: arguments.map { [node, _1] }, keywords:, spread:)
  end

  def wrong?(...) = !Sigfactory::ListedRecords.wrong([call(...)], Set["::Coupon"]).empty?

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
end
