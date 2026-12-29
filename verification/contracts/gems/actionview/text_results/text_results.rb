# frozen_string_literal: true

# The contract of four helpers of Action View that write a text for a
# reader: truncate gives an html-safe text or nil, simple_format an
# html-safe text, pluralize a String of its own, and time_ago_in_words the
# words of the locale. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It writes no signature and gives the gem no type. It
# loads no gem; text_results_conformance.rb calls the helpers.

require_relative "../../../contract"

module Contracts
  class TextResults < Contract
    about "truncate gives an html-safe text, or nil for nil; simple_format gives an html-safe text; pluralize and time_ago_in_words give a String that is not marked as safe. It speaks of texts in valid UTF-8 alone."
    after "html_results"

    stands_on "actionview",
      "lib/action_view/helpers/text_helper.rb" => [
        "ActionView::Helpers::TextHelper#truncate: if text",
        "ActionView::Helpers::TextHelper#truncate: content = options[:escape] == false ? content.html_safe : ERB::Util.html_escape(content)",
        "ActionView::Helpers::TextHelper#truncate: content",
        "ActionView::Helpers::TextHelper#pluralize: \"\#{count || 0} \#{word}\"",
        "ActionView::Helpers::TextHelper#simple_format: content_tag(wrapper_tag, nil, html_options)",
        "ActionView::Helpers::TextHelper#simple_format: }.join(\"\\n\\n\").html_safe"
      ],
      "lib/action_view/helpers/date_helper.rb" => [
        "ActionView::Helpers::DateHelper#time_ago_in_words: distance_of_time_in_words(from_time, Time.now, options)",
        "ActionView::Helpers::DateHelper#distance_of_time_in_words: when 2...45           then locale.t :x_minutes,      count: distance_in_minutes"
      ]
    at_run_time "the words of the locale for a distance of time", assumed: "each is a String with every plural form that the locale asks for, as in the locale files of Rails, or the whole entry is missing, for which I18n gives a String too"
    at_run_time "ActionView::Helpers::SanitizeHelper.sanitizer_vendor", free: "it decides what is left of the text of simple_format, and content_tag gives a safe text for whatever is left"
    observed_by "text_results_conformance"

    # What each call gave: nil, a text that is marked as safe, or a plain
    # String.
    SEEN = {
      results: {
        "truncate" => { "nil" => "nothing", "short" => "safe", "long" => "safe", "with a block" => "safe", "not escaped" => "safe", "safe text" => "safe", "empty" => "safe" },
        "pluralize" => { "one" => "plain", "many" => "plain", "nil" => "plain", "numeral" => "plain", "with its plural" => "plain", "safe word" => "plain" },
        "simple_format" => { "nil" => "safe", "empty" => "safe", "one" => "safe", "two" => "safe", "not sanitized" => "safe", "safe text" => "safe" },
        "time_ago_in_words" => { "seconds" => "plain", "minutes" => "plain", "hours" => "plain", "days" => "plain", "months" => "plain", "years" => "plain", "ahead" => "plain", "missing" => "plain" }
      }
    }.freeze
    GIVEN = %w[nothing safe plain].freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # The call of the model that a row of the conformance makes.
    def self.call(method, row)
      case method
      when "truncate" then "(.truncate #{row != "nil"} #{row != "not escaped"} #{row == "with a block"})"
      when "pluralize" then ".pluralize"
      when "simple_format" then "(.simpleFormat #{{ "nil" => 0, "empty" => 0, "two" => 2 }.fetch(row, 1)})"
      else "(.timeAgo .plain)"
      end
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      SEEN.fetch(:results).each_key do |method|
        rows = results.fetch(method)
        seen = SEEN[:results].fetch(method).keys.map do |row|
          given = rows.fetch(row)
          lean.tuple(call(method, row), lean.tag(GIVEN.include?(given) ? given : "other"))
        end
        lean.decide "agrees", lean.list(seen), about: "#{method} gave what its body ends with."
      end
    end

    def self.examples(_probe, _report) = nil
  end
end
