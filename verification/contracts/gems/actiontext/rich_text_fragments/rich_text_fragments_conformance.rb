# frozen_string_literal: true

# Reads the class of what each way to a fragment gives: from a text, a
# fragment, a node set of Nokogiri's, nil, and a number; after an edit; and
# from a content that was made with and without its canonical form.

require_relative "../../../conformance"
require_relative "../without_engine"

Contracts::Conformance.run("rich_text_fragments", plan: :required) do |check|
  WithoutEngine.load
  WithoutEngine.stand_in

  name = ->(value) { Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(value)) }
  html = %(<div><p>a</p><action-text-attachment sgid="none"></action-text-attachment></div>)
  classes = []
  check.observing do
    fragment = ActionText::Fragment
    given = [html, "", nil, 7, Nokogiri::HTML5.fragment(html), Nokogiri::HTML4.fragment(html), fragment.wrap(html)].flat_map { [fragment.wrap(_1), fragment.from_html(_1)] }
    edited = given.flat_map { |each| [each.update { 7 }, each.update { |source| source.children.remove }, each.replace("p") { nil }, each.replace("p") { "<b>b</b>" }] }
    contents = [html, "", nil, fragment.wrap(html)].flat_map { [ActionText::Content.new(_1), ActionText::Content.new(_1, canonicalize: false)] }
    classes = [*given, *edited, *contents.map(&:fragment), contents.first.dup.fragment].map(&name).uniq
  end
  check.saw(classes: classes.sort)
end
