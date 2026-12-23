# frozen_string_literal: true

# The contract of the fragments of rich text: Fragment.wrap, and what an
# edit of a fragment gives, is a Fragment, and content.fragment is one.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; rich_text_fragments_conformance.rb
# calls them.

require_relative "../../../contract"

module Contracts
  class RichTextFragments < Contract
    about "ActionText::Fragment.wrap and .from_html, an edit of a fragment with update or replace, and the fragment of a rich text's content give an ActionText::Fragment."

    FRAGMENT = "ActionText::Fragment"
    WRAP = %w[wrap from_html].map { "#{FRAGMENT}::<<self##{_1}" }.freeze
    CANONICAL = "ActionText::Content::<<self#fragment_by_canonicalizing_content"
    # The last steps of a Content's fragment: the galleries, and on a later
    # Action Text the raw Markdown after them.
    GALLERIES = %w[fragment_by_canonicalizing_attachment_galleries fragment_by_replacing_attachment_gallery_nodes].map { "ActionText::AttachmentGallery::<<self##{_1}" }.freeze
    MARKDOWN = "ActionText::MarkdownConversion#fragment_by_unwrapping_raw_markdown_tags"

    stands_on "actiontext",
      "lib/action_text/fragment.rb" => [
        "ActionText::Fragment::<<self#wrap: from_html(fragment_or_html)",
        "ActionText::Fragment::<<self#from_html: new(ActionText::HtmlConversion.fragment_for_html(html.to_s.strip))",
        "ActionText::Fragment#update: self.class.new(source)",
        "ActionText::Fragment#replace: update do |source|"
      ],
      "lib/action_text/content.rb" => [
        "ActionText::Content#initialize: @fragment = self.class.fragment_by_canonicalizing_content(content)",
        "ActionText::Content#initialize: @fragment = ActionText::Fragment.wrap(content)",
        "ActionText::Content::<<self#fragment_by_canonicalizing_content: fragment = ActionText::AttachmentGallery.fragment_by_canonicalizing_attachment_galleries(fragment)"
      ],
      "lib/action_text/attachment_gallery.rb" => [
        "ActionText::AttachmentGallery::<<self#fragment_by_canonicalizing_attachment_galleries: fragment_by_replacing_attachment_gallery_nodes(content) do |node|",
        "ActionText::AttachmentGallery::<<self#fragment_by_replacing_attachment_gallery_nodes: Fragment.wrap(content).update do |source|"
      ]
    # A later Action Text takes the raw Markdown out in a step of its own.
    stands_on "actiontext", { "lib/action_text/markdown_conversion.rb" => [
      "ActionText::MarkdownConversion#fragment_by_unwrapping_raw_markdown_tags: ActionText::Fragment.wrap(fragment).update do |source|"
    ] }, part: :markdown
    at_run_time "the class whose method runs", guarded: "a class below Fragment gives its own object, which is a Fragment. The booted app and its texts are asked for any class that " \
      "answers new, from_html, update, or a step of the content ahead of these bodies"
    at_run_time "what the block of an edit does", free: "it changes the nodes of the copy, and the fragment is made of the copy after it"
    observed_by "rich_text_fragments_conformance"

    GIVEN = "::#{FRAGMENT}"
    EDIT = "{ (untyped) -> untyped } -> #{GIVEN}"
    # What runs on the object of a class: a def there stands ahead of the
    # body that is read here.
    STEPS = [CANONICAL, *GALLERIES, *WRAP].freeze
    HELD = { makes: FRAGMENT, closed: true }.freeze
    gives WRAP.first, "(untyped) -> #{GIVEN}", by: WRAP, core: [WRAP.last], **HELD
    gives WRAP.last, "(untyped) -> #{GIVEN}", by: [WRAP.last], **HELD
    gives "#{FRAGMENT}#update", "() #{EDIT}", by: ["#{FRAGMENT}#update"], **HELD
    gives "#{FRAGMENT}#replace", "(untyped) #{EDIT}", by: %W[#{FRAGMENT}#replace #{FRAGMENT}#update], calls: ["#{FRAGMENT}#update"], **HELD
    gives "ActionText::Content#fragment", "() -> #{GIVEN}", reads: "@fragment", calls: ["#{FRAGMENT}#update"], core: STEPS,
      by: ["ActionText::Content#initialize", *STEPS, MARKDOWN, "#{FRAGMENT}#update"], kept_names: [MARKDOWN.split("#").last], **HELD

    # The class that each call gave.
    SEEN = { classes: [FRAGMENT] }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      classes = report.fetch("observations").fetch("classes")
      lean.decide "agrees", lean.list(classes.map { lean.string(_1) }), about: "Each call gave a Fragment, as the last step of its body does."
    end

    def self.examples(_probe, _report) = nil
  end
end
