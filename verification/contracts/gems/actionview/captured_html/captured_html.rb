# frozen_string_literal: true

# The contract of the helpers of Action View that give a buffer or nil:
# capture, which gives what a block wrote or ended with, and sanitize.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; captured_html_conformance.rb loads
# Action View.

require_relative "../../../contract"

module Contracts
  class CapturedHtml < Contract
    about "Action View's capture and sanitize give an ActiveSupport::SafeBuffer or nil."

    CAPTURE = "ActionView::Helpers::CaptureHelper#capture"
    SANITIZE = "ActionView::Helpers::SanitizeHelper#sanitize"
    TO_S = "ActionView::OutputBuffer#to_s"
    ESCAPE = "ActiveSupport::CoreExt::ERBUtil#html_escape"
    SAFE = "String#html_safe"

    stands_on "activesupport",
      "lib/active_support/core_ext/string/output_safety.rb" => ["String#html_safe: ActiveSupport::SafeBuffer.new(self)", "ActiveSupport::SafeBuffer#to_s: self"],
      "lib/active_support/core_ext/erb/util.rb" => ["ActiveSupport::CoreExt::ERBUtil#html_escape@1: unwrapped_html_escape(s).html_safe"]
    stands_on "actionview",
      "lib/action_view/helpers/capture_helper.rb" => ["ActionView::Helpers::CaptureHelper#capture: string.to_s", "ActionView::Helpers::CaptureHelper#capture: ERB::Util.html_escape(string)"],
      "lib/action_view/buffers.rb" => ["ActionView::OutputBuffer#to_s: @raw_buffer.html_safe"],
      "lib/action_view/helpers/sanitize_helper.rb" => ["ActionView::Helpers::SanitizeHelper#sanitize: self.class.safe_list_sanitizer.sanitize(html, options)&.html_safe"]
    at_run_time "@output_buffer", free: "It decides what the block wrote. Whatever that is, the body gives it only as a buffer, and else gives nil."
    at_run_time "@raw_buffer", guarded: "The class writes a String there. A write of the app's takes the type of capture away."
    at_run_time "@safe_list_sanitizer", free: "It decides which text sanitize gives. The body asks that text for html_safe."
    at_run_time "ActiveSupport::SafeBuffer#@html_unsafe", free: "It decides what is escaped. The value is a buffer either way."
    observed_by "captured_html_conformance"
    assumes "the sanitizer that a gem gives a view answers with a text or nil"
    assumes "a subclass of String gives a String from to_s"

    BUFFER = "::ActiveSupport::SafeBuffer | nil"
    CAPTURED = "(*untyped, **untyped) ?{ (*untyped, **untyped) -> untyped } -> (#{BUFFER})"
    SANITIZED = "(untyped html, ?untyped options) -> (#{BUFFER})"
    MADE = ["ActiveSupport::SafeBuffer"].freeze

    gives CAPTURE, CAPTURED, by: [CAPTURE, TO_S, "#{ESCAPE}@1", SAFE], calls: [TO_S, SAFE], kept_names: %w[html_escape html_safe], makes: MADE
    # A sanitizer of the app's own may give an object that is no text, so a
    # def of these names anywhere takes the type away.
    gives SANITIZE, SANITIZED, by: [SANITIZE, SAFE], calls: [SAFE], closed: true, kept_names: %w[html_safe safe_list_sanitizer sanitize], makes: MADE

    # What each block or text gave, by the way it takes through the body.
    SEEN = {
      "captured" => %w[buffer buffer buffer buffer buffer nil nil nil],
      "sanitized" => %w[buffer buffer buffer nil]
    }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      value = ->(given) { { "buffer" => ".buffer", "nil" => ".nothing" }.fetch(given, ".other") }
      lean.decide "agrees", lean.list(seen.fetch("captured").map(&value)), lean.list(seen.fetch("sanitized").map(&value)),
        about: "Each block and each text gave what the model gives it, which is a buffer or nil."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "module ActiveSupport\n  class SafeBuffer < ::String\n  end\nend\nclass Page\n  def capture: #{CAPTURED}\n  def sanitize: #{SANITIZED}\nend\n")
      probe.accepts "page.capture { 1 }", page: "::Page", as: BUFFER
      probe.refuses "page.capture { 1 }", page: "::Page", as: "::ActiveSupport::SafeBuffer"
      probe.accepts "page.sanitize(\"<b>\", tags: [\"b\"])", page: "::Page", as: BUFFER
      probe.refuses "page.sanitize(\"<b>\")", page: "::Page", as: "::Integer"
    end
  end
end
