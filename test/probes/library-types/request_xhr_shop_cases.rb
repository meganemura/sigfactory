# frozen_string_literal: true

# The alias and its original read the request header in the same way.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/header_probe.rb" => <<~RUBY
      class HeaderProbe
        def plain = ActionDispatch::Request.new({}).xml_http_request?
        def asked = ActionDispatch::Request.new("HTTP_X_REQUESTED_WITH" => "XMLHttpRequest").xhr?
      end
    RUBY
  }
}.freeze
CASES = [
  ["no header", nil, "false", "HeaderProbe#plain"],
  ["the request header through the alias", nil, "true", "HeaderProbe#asked"]
].freeze
