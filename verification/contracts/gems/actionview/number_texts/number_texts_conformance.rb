# frozen_string_literal: true

# Calls number_to_currency and number_with_delimiter on a view of its own,
# with each kind of number, with texts, and with nil, under Rails' own
# formats and under those of a locale of its own, and hands the contract
# what each call gave. It loads no application.

require_relative "../../../conformance"

Contracts::Conformance.run("number_texts", application: false, plan: :required) do |check|
  require "bigdecimal"
  require "action_view"

  I18n.backend.store_translations(:sigfactory, number: { format: { separator: ",", delimiter: "." }, currency: { format: { format: "%n %u", unit: "<b>" } } })
  I18n.available_locales = [:en, :sigfactory]
  page = ActionView::Base.with_empty_template_cache.new(ActionView::LookupContext.new([]), {}, nil)
  values = {
    "nil" => nil, "false" => false, "integer" => 1234, "negative" => -1234, "float" => 1234.5, "decimal" => BigDecimal("1234.5"), "rational" => Rational(2469, 2),
    "numeral" => "1234.5", "words" => "<i>ten</i>", "safe words" => "<i>ten</i>".html_safe
  }
  given = lambda do |&call|
    result = call.()
    next "nothing" if result.nil?
    next result.class.name unless result.is_a?(String)

    result.html_safe? ? "safe" : "unmarked"
  rescue ActionView::Helpers::NumberHelper::InvalidNumberError
    "raised"
  end

  results = check.observing do
    check.holds("a number is written in the format") { [page.number_to_currency(1234.5), page.number_with_delimiter(1234567)] == ["$1,234.50", "1,234,567"] }
    check.holds("the unit of the caller is escaped, so the text may be marked as safe") { page.number_to_currency(1, unit: "<b>") == "&lt;b&gt;1.00" }
    check.holds("words that are no number come back as they are from number_with_delimiter") { page.number_with_delimiter("<i>ten</i>") == "<i>ten</i>" }
    check.holds("true and a Symbol come back as they are from number_with_delimiter") { [true, :ten].all? { |value| page.number_with_delimiter(value).equal?(value) } }
    broken = 255.chr.force_encoding("UTF-8")
    check.holds("a text with an invalid byte, and one in UTF-16, raise, so the contract leaves them out") do
      [broken, "12".encode("UTF-16LE")].product(%i[number_to_currency number_with_delimiter]).all? do |text, method|
        page.public_send(method, text)
        false
      rescue ArgumentError, Encoding::CompatibilityError
        true
      end
    end
    %i[number_to_currency number_with_delimiter].to_h do |method|
      rows = values.transform_values do |value|
        kinds = [{}, { locale: :sigfactory }].map { |options| given.() { page.public_send(method, value, options) } }.uniq
        kinds.one? ? kinds.first : kinds.join(" or ")
      end
      %w[integer words nil].each { |name| rows["#{name}, or raise"] = given.() { page.public_send(method, values.fetch(name), raise: true) } }
      [method.to_s, rows]
    end
  end
  check.saw(results:)
end
