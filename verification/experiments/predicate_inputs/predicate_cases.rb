# frozen_string_literal: true

require "minitest/autorun"
require "ripper"
require_relative "../../../lib/sigfactory"

module PredicateCases
  def each_input
    converter = Encoding::Converter.new("UTF-8", "UTF-16")
    assert_nil converter == :@ident
    assert_nil converter == :format
    # The third case starts from the matching source and changes one operand.
    yield true, true, converter
    yield false, false, converter
    yield nil, true, converter
  end

  def observe(owner, name, expected)
    results = []
    trace = TracePoint.new(:return) do |event|
      results << event.return_value if event.defined_class == owner && event.method_id == name
    end
    trace.enable { yield }
    refute_empty results, name.to_s
    results.each { |result| assert expected.equal?(result), "#{name} returned #{result.inspect}, expected #{expected.inspect}" }
  end
end
