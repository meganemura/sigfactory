# frozen_string_literal: true

require "minitest/autorun"
require_relative "format_registration"

class FormatRegistrationTest < Minitest::Test
  def test_registration_only
    cases = {
      'f.html; f.json { render }' => :base,
      'f.rss; f.html' => :rss,
      'f.svg' => :svg,
      'f.turbo_stream' => :custom,
      'f.instance_exec { html { 42 }; "x" }' => :other_selector,
      'f.any(:html)' => :arguments,
      'setup; f.html' => :indirect,
      'f.html { |variant| variant.phone }' => :unsupported
    }
    cases.each do |arms, expected|
      source = "def show; respond_to { |f| #{arms} }; end"
      assert_equal({expected => 1}, YieldScope.count(source, classifier: FormatRegistration), arms)
    end
  end
end
