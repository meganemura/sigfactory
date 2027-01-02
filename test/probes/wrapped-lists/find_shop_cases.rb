# frozen_string_literal: true
# `find(Array(value))` of an untyped value gives a list of records, whatever the
# value is: the rounds read a list there, and the checker alone chose no
# overload of `find`. The three files of the shop that are written again
# prepend a module, which may define any method, so the rule would stay off.
# A run-time value is a literal, since the app does not run here.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/services/overrides/blank_errors_override.rb" => "# frozen_string_literal: true\n",
  "app/services/overrides/error_summary_override.rb" => "# frozen_string_literal: true\n",
  "app/services/shipping_quote.rb" => "# frozen_string_literal: true\n\nclass ShippingQuote\n  def price(zone:) = 1\nend\n",
  "app/models/probe_finder.rb" => <<~SRC
    class ProbeFinder
      def one(ids) = Customer.find(Array(ids))
      def through(ids) = Customer.all.find(Array(ids))
      def block(ids) = Customer.find(Array(ids)) { |each| each }
      def bare(ids) = Customer.find(ids)
    end
  SRC
}, "config" => ["Sigfactory.infer_types = true"] }.freeze
CASES = [
  ["the list", nil, "[]", "ProbeFinder#one"], ["the list of a relation", nil, "[]", "ProbeFinder#through"],
  ["a block", nil, "nil", "ProbeFinder#block"], ["no list", nil, "[]", "ProbeFinder#bare"]
].freeze
