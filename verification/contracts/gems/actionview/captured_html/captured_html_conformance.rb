# frozen_string_literal: true

# Calls capture with a block that takes each way through its body, and
# sanitize with a text of each kind, on a view of its own.
#
# Boundary: it makes a view with no template and touches no file.

require_relative "../../../conformance"

Contracts::Conformance.run("captured_html", application: false, plan: :required) do |check|
  require "action_view"

  kind = ->(given) { given.nil? ? "nil" : given.instance_of?(ActiveSupport::SafeBuffer) ? "buffer" : given.class.name.to_s }
  captured = sanitized = nil
  check.observing do
    page = ActionView::Base.with_empty_template_cache.new(ActionView::LookupContext.new([]), {}, nil)
    captured = [
      page.capture { page.concat("<b>") },
      page.capture { page.output_buffer },
      page.capture { ActionView::OutputBuffer.new("<b>") },
      page.capture { "<b>".html_safe },
      page.capture("<b>") { _1 },
      page.capture { nil },
      page.capture { 7 },
      page.capture { [] }
    ]
    sanitized = [page.sanitize("<b>Paid</b><script>"), page.sanitize(""), page.sanitize("<b>".html_safe, tags: []), page.sanitize(nil)]
    check.holds("each buffer that a view may write to gives a buffer") do
      made = []
      page.output_buffer = ActionView::StreamingBuffer.new(->(text) { made << text })
      [page.capture { page.concat("<b>") }, page.capture { 7 }].map(&kind) == %w[buffer nil]
    end
    check.holds("a sanitizer whose value has an html_safe of its own decides what sanitize gives") do
      other = Class.new(ActionView::Base.with_empty_template_cache)
      odd = Class.new { def html_safe = 7 }.new
      other.safe_list_sanitizer = Class.new { define_method(:sanitize) { |*| odd } }.new
      other.new(ActionView::LookupContext.new([]), {}, nil).sanitize("<b>") == 7
    end
  end
  check.saw(captured: captured.map(&kind), sanitized: sanitized.map(&kind))
end
