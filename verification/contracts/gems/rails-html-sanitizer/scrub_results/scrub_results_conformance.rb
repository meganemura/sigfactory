# frozen_string_literal: true

# Scrubs four nodes and asks for three attributes on the installed
# sanitizer.
#
# Boundary: it makes scrubbers of its own and touches no file.

require_relative "../../../conformance"

Contracts::Conformance.run("scrub_results", application: false, plan: :required) do |check|
  require "rails-html-sanitizer"

  scrubber = Rails::HTML::PermitScrubber.new
  scrubber.tags = %w[b]
  lenient = Class.new(Rails::HTML::PermitScrubber) { def scrub_node(_node) = Loofah::Scrubber::CONTINUE }.new
  lenient.tags = %w[b]
  empty = Class.new(Array) { def include?(_name) = nil }
  marks = { Loofah::Scrubber::CONTINUE => "go", Loofah::Scrubber::STOP => "stop" }.compare_by_identity
  given = asked = nil
  check.observing do
    text, kept, dropped = Loofah.html5_fragment("plain<b>kept</b><i>dropped</i>").children.to_a
    again = Loofah.html5_fragment("<i>dropped</i>").children.first
    given = [scrubber.scrub(text), scrubber.scrub(kept), scrubber.scrub(dropped), lenient.scrub(again)]
    scrubber.attributes = %w[href]
    asked = %w[href onclick].map { scrubber.send(:scrub_attribute?, _1) }
    scrubber.attributes = empty.new
    asked << scrubber.send(:scrub_attribute?, "href")
  end
  check.saw(marks: given.map { marks.fetch(_1, "other") }, class: given.map { _1.class.name }.uniq.join(" "), asked: asked.map { _1.class.name })
end
