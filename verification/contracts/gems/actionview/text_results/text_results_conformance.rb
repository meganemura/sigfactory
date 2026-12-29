# frozen_string_literal: true

# Calls truncate, pluralize, simple_format, and time_ago_in_words on a view
# of its own, with the texts and the times that take each way through their
# bodies, and hands the contract what each call gave. It loads no
# application.

require_relative "../../../conformance"

Contracts::Conformance.run("text_results", application: false, plan: :required) do |check|
  require "active_support/all"
  require "action_view"

  page = ActionView::Base.with_empty_template_cache.new(ActionView::LookupContext.new([]), {}, nil)
  kind = lambda do |value|
    next "nothing" if value.nil?
    next value.class.name unless value.is_a?(String)

    value.html_safe? ? "safe" : "plain"
  end
  long = "<i>one</i> two three four five six"

  results = check.observing do
    check.holds("truncate escapes the text, and leaves it as it is where the caller says so") do
      [page.truncate("<b>", length: 9), page.truncate("<b>", length: 9, escape: false)] == ["&lt;b&gt;", "<b>"]
    end
    check.holds("the block of truncate runs only where the text was cut, and what it gives is escaped") do
      [page.truncate("one", length: 9) { "<b>" }, page.truncate("one two three", length: 9) { "<b>" }] == ["one", "one tw...&lt;b&gt;"]
    end
    check.holds("simple_format takes a script out of the text") { page.simple_format("a<script>b</script>") == "<p>ab</p>" }
    check.holds("pluralize leaves the word unescaped, so the view escapes it") { page.pluralize(2, "<b>", "<b>") == "2 <b>" }
    broken = 255.chr.force_encoding("UTF-8")
    check.holds("simple_format and pluralize raise for a text with an invalid byte, so the contract leaves it out") do
      [-> { page.simple_format(broken) }, -> { page.pluralize(2, broken) }].all? do |call|
        call.()
        false
      rescue ArgumentError
        true
      end
    end
    given = {
      "truncate" => {
        "nil" => page.truncate(nil), "short" => page.truncate("one"), "long" => page.truncate(long, length: 12), "with a block" => page.truncate(long, length: 12) { "more" },
        "not escaped" => page.truncate(long, length: 12, escape: false), "safe text" => page.truncate(long.html_safe, length: 12), "empty" => page.truncate("")
      },
      "pluralize" => {
        "one" => page.pluralize(1, "order"), "many" => page.pluralize(2, "order"), "nil" => page.pluralize(nil, "order"), "numeral" => page.pluralize("1.0", "order"),
        "with its plural" => page.pluralize(2, "person", plural: "users"), "safe word" => page.pluralize(2, "order".html_safe)
      },
      "simple_format" => {
        "nil" => page.simple_format(nil), "empty" => page.simple_format(""), "one" => page.simple_format("one"), "two" => page.simple_format("one\n\ntwo"),
        "not sanitized" => page.simple_format("<b>one", {}, sanitize: false), "safe text" => page.simple_format("one".html_safe)
      },
      "time_ago_in_words" => {
        "seconds" => page.time_ago_in_words(5.seconds.ago, include_seconds: true), "minutes" => page.time_ago_in_words(5.minutes.ago), "hours" => page.time_ago_in_words(5.hours.ago),
        "days" => page.time_ago_in_words(5.days.ago), "months" => page.time_ago_in_words(5.months.ago), "years" => page.time_ago_in_words(5.years.ago),
        "ahead" => page.time_ago_in_words(5.minutes.from_now), "missing" => page.time_ago_in_words(5.minutes.ago, scope: :"sigfactory.missing")
      }
    }
    given.transform_values { |rows| rows.transform_values(&kind) }
  end
  check.saw(results:)
end
