# frozen_string_literal: true

require "minitest/autorun"
require_relative "predicates"

class PredicatesTest < Minitest::Test
  def test_only_the_reviewed_chain
    expression = 'user_agent.browser.match?(/Shop/)'
    check = lambda do |input|
      ast = Prism.parse("class Shop < PlatformAgent\n  def visible? = #{input}\nend")
      Predicates.locate(ast, 2)
    end
    assert_equal ["Shop", :visible?], check.call(expression)
    ["user_agent&.browser.match?(/Shop/)", "other.browser.match?(/Shop/)",
     "user_agent.browser.match?(pattern)", "user_agent.browser&.match?(/Shop/)",
     "user_agent.browser.match?(/Shop/) || nil"].each do |input|
      assert_nil check.call(input)
    end
  end

  def test_an_unreviewed_receiver_can_break_the_contract
    browser = Object.new
    def browser.match?(pattern) = nil
    assert_nil browser.match?(/Shop/)
  end
end
