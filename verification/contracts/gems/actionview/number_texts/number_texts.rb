# frozen_string_literal: true

# The contract of the two number helpers of Action View that write a
# number for a reader: number_to_currency and number_with_delimiter give a
# text for a number and nil for nil, and mark the text as safe where the
# number is one. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It writes no signature and gives the gem no type. It
# loads no gem; number_texts_conformance.rb calls the helpers.

require_relative "../../../contract"

module Contracts
  class NumberTexts < Contract
    about "number_to_currency and number_with_delimiter give a String for a number or a text and nil for nil, and an html-safe one where the value is a number. It speaks of nil, false, numbers, and texts in valid UTF-8 alone."
    after "html_results"

    stands_on "actionview", "lib/action_view/helpers/number_helper.rb" => [
      "ActionView::Helpers::NumberHelper#number_to_currency: delegate_number_helper_method(:number_to_currency, number, options)",
      "ActionView::Helpers::NumberHelper#number_with_delimiter: delegate_number_helper_method(:number_to_delimited, number, options)",
      "ActionView::Helpers::NumberHelper#delegate_number_helper_method: return unless number",
      "ActionView::Helpers::NumberHelper#wrap_with_output_safety_handling: raise InvalidNumberError, number if raise_on_invalid && !valid_float",
      "ActionView::Helpers::NumberHelper#wrap_with_output_safety_handling: if valid_float || number.html_safe?",
      "ActionView::Helpers::NumberHelper#wrap_with_output_safety_handling: formatted_number.html_safe",
      "ActionView::Helpers::NumberHelper#valid_float?: !parse_float(number, false).nil?"
    ]
    stands_on "activesupport",
      "lib/active_support/number_helper/number_converter.rb" => ["ActiveSupport::NumberHelper::NumberConverter#execute: elsif validate_float? && !valid_bigdecimal"],
      "lib/active_support/number_helper/number_to_currency_converter.rb" => [
        'ActiveSupport::NumberHelper::NumberToCurrencyConverter#convert: format.gsub("%n", number_s).gsub("%u", options[:unit])'
      ],
      "lib/active_support/number_helper/number_to_delimited_converter.rb" => [
        "ActiveSupport::NumberHelper::NumberToDelimitedConverter#convert: parts.join(options[:separator])"
      ]
    at_run_time "the formats of the locale", assumed: "each is a String, significant is false, and a precision is not below 0, as in the locale file of Rails. Such formats decide what the text says, and not that it is one"
    at_run_time "ActiveSupport::NumberHelper::NumberConverter.validate_float", free: "it decides whether a text from which BigDecimal reads no number is written in the format or given back as it is, and both are a String"
    observed_by "number_texts_conformance"

    # What each call gave for each kind of value: nil, a text that is
    # marked as safe, a text that is not, or the error of raise: true.
    SEEN = {
      results: %w[number_to_currency number_with_delimiter].to_h do |method|
        [method, {
          "nil" => "nothing", "false" => "nothing", "integer" => "safe", "negative" => "safe", "float" => "safe", "decimal" => "safe", "rational" => "safe",
          "numeral" => "safe", "words" => "unmarked", "safe words" => "safe", "integer, or raise" => "safe", "words, or raise" => "raised", "nil, or raise" => "nothing"
        }]
      end
    }.freeze
    # The value of the model that each row passes: its kind, whether the
    # text says it is safe, and whether the call asks to raise.
    MODEL = {
      "nil" => [:absent, false, false], "false" => [:absent, false, false], "integer" => [:number, false, false], "negative" => [:number, false, false],
      "float" => [:number, false, false], "decimal" => [:number, false, false], "rational" => [:number, false, false], "numeral" => [:number, false, false],
      "words" => [:words, false, false], "safe words" => [:words, true, false], "integer, or raise" => [:number, false, true],
      "words, or raise" => [:words, false, true], "nil, or raise" => [:absent, false, true]
    }.freeze
    GIVEN = %w[nothing safe unmarked raised].freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      SEEN.fetch(:results).each_key do |method|
        rows = results.fetch(method)
        seen = MODEL.map do |name, (kind, safe, strict)|
          given = rows.fetch(name)
          lean.tuple(lean.tag(kind), safe.to_s, strict.to_s, lean.tag(GIVEN.include?(given) ? given : "other"))
        end
        lean.decide "agrees", lean.list(seen), about: "#{method} gave nil for nil, a safe text for a number, and a text for words."
      end
    end

    def self.examples(_probe, _report) = nil
  end
end
