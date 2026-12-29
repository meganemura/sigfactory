# frozen_string_literal: true

require "minitest/autorun"
require_relative "reflected_dispatch"

class ReflectedDispatchTest < Minitest::Test
  def setup
    @scan = Chain::ReflectedDispatch.new({"modules"=>{},"constants"=>[]},Set.new)
    @scan.attach_external(Chain::Graph.new,[],nil)
    @scan.instance_variable_set(:@needs,Set.new)
    reader = Object.new
    def reader.result(token)
      ["::Integer","nil"] if token == 'external:[["::Shop::GeneratedAttributeMethods",false,"price"],null]'
    end
    @scan.readers(reader,reader)
  end

  def test_occurrences
    calls = Prism.parse("price; price; price(1); price { 1 }").value.statements.body
    result = calls.map { |call| @scan.shared_result("Shop::GeneratedAttributeMethods",false,call) }
    assert_equal [Set["::Integer","nil"]]*2 + [nil,nil],result
    assert_equal 2,@scan.reader_sites.values.first.size
    assert_nil @scan.shared_result("Shop",false,calls.first)
    assert_nil @scan.shared_result("Shop::GeneratedAttributeMethods",true,calls.first)
  end
end
