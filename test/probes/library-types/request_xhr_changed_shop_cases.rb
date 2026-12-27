# frozen_string_literal: true

# A replacement matcher changes the return of both names after boot.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/change_match.rb" => <<~RUBY,
      module ChangeMatch
        def self.install = Regexp.define_method(:match?) { |*| 7 }
      end
    RUBY
    "app/models/header_probe.rb" => <<~RUBY
      class HeaderProbe
        def plain = ActionDispatch::Request.new({}).xml_http_request?
        def asked = ActionDispatch::Request.new({}).xhr?
      end
    RUBY
  }
}.freeze
CASES = [
  ["the matcher replaced after boot", nil, "7", "HeaderProbe#plain"],
  ["the alias after the matcher changes", nil, "7", "HeaderProbe#asked"]
].freeze
