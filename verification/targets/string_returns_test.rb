# frozen_string_literal: true

require "minitest/autorun"
require_relative "case_returns"

class StringReturnsTest < Minitest::Test
  def observe(expr)
    CaseReturns.scan("test.rb" => "class Example\n def label\n #{expr}\n end\nend")["Example#label"]
  end

  def test_interpolations_are_separate_reads
    row = observe('"https://example/#{repo.name}/#{repo.name}"')
    assert_equal :bare, row.fetch(:context)
    assert_equal ['.literal "https://example/"', ".splice 1", '.literal "/"', ".splice 3"], row.fetch(:chunks)
    assert_equal :ivar, observe('@label = "#{@name}"').fetch(:context)
    assert_equal :bare, observe('""').fetch(:context)
  end

  def test_writer_result_is_discarded_but_a_safe_call_can_skip_the_write
    object = Object.new
    def object.format=(_value)
      :ignored
    end
    assert_equal :ignored, object.public_send(:format=, "html")
    assert_equal "html", (object.format = "html")
    assert_equal :writer, observe('request.format = "html"').fetch(:context)
    object = nil
    assert_nil(object&.format = "html")
    assert_nil observe('request&.format = "html"')
    assert_nil observe('request.public_send(:format=, "html")')
  end

  def test_no_hidden_exits_or_forwarded_blocks
    ['"#{return 42}"', '"#{yield}"', '"#{fetch { return 1 }}"',
     '"#{foo; bar}"', '"#{call(42)}"', '"#{name}".strip', '@name ||= "x"',
     'request.format=("html") rescue nil', 'request&.format = "#{name}"',
     'request.format = 123', 'return nil if bad; "ok"'].each do |expr|
      assert_nil observe(expr), expr
    end
  end

  def test_case_can_select_on_an_instance_variable
    assert_equal ["daily"], observe('case @days; when 0..3 then "daily"; else "wait"; end').fetch(:arms)
    assert_nil observe('case yield; when 0..3 then "daily"; else "wait"; end')
  end
end
