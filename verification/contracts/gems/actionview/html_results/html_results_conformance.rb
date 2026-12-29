# frozen_string_literal: true

# Calls each helper of the contract on a view of its own and hands the
# contract the class of what each call gave: with the forms of argument
# that lead to each end of the body, a block among them, and with the
# markup against exfiltration turned on, which adds the value to another
# buffer. It also checks what takes a type away: a helper of the view that
# answers `tag` or `content_tag` decides what image_tag and link_to give,
# and an instance variable that somebody writes decides what content_tag
# gives.

require_relative "../../../conformance"

Contracts::Conformance.run("html_results", plan: :required) do |check|
  require "action_view"
  require "active_support/core_ext/string/output_safety"

  prevention = ActionView::Helpers::ContentExfiltrationPreventionHelper
  view = lambda do |*mixins|
    made = Class.new(ActionView::Base.with_empty_template_cache) do
      # What a request gives a view: a form with no token, and a path as it is.
      def protect_against_forgery? = false
      mixins.each { include _1 }
    end
    made.new(ActionView::LookupContext.new([]), {}, nil)
  end
  kind = lambda do |given|
    next "buffer" if given.instance_of?(ActiveSupport::SafeBuffer)

    given.instance_of?(ActionView::Helpers::TagHelper::TagBuilder) ? "builder" : given.class.name.to_s
  end

  seen = check.observing do
    page = view.()
    buffer = "<b>".html_safe
    prevented = lambda do |&call|
      before = prevention.prepend_content_exfiltration_prevention
      prevention.prepend_content_exfiltration_prevention = true
      call.()
    ensure
      prevention.prepend_content_exfiltration_prevention = before
    end
    found = {
      "html_safe" => ["<br>".html_safe],
      "plus" => [buffer + "&", "<i>".html_safe.concat("&"), "<i>".html_safe.safe_concat("&")],
      "tag" => [page.tag("br"), page.tag(:form, { id: "order" }, true), page.tag],
      "elements" => [page.tag.div("Paid", class: "note"), page.tag.div { "Paid" }, page.tag.br, page.tag.circle, page.tag.price_list("Paid", id: 1), page.tag.price_list { "Paid" }],
      "content_tag" => [page.content_tag(:p, "Paid", class: "note"), page.content_tag(:p) { "Paid" }],
      "raw" => [page.raw("<b>"), page.raw(:paid), page.raw(nil), page.raw(buffer)],
      "safe_join" => [page.safe_join(["<b>", buffer], ", "), page.safe_join([])],
      "link_to" => [page.link_to("Order", "/orders/1"), page.link_to("/orders/1", class: "row") { "Order" }],
      "button_tag" => [page.button_tag, page.button_tag("Pay", class: "row"), page.button_tag(class: "row") { "Pay" }],
      "image_tag" => [page.image_tag("/logo.png", alt: "Shop")],
      "button_to" => [page.button_to("Pay", "/orders/1"), page.button_to("/orders/1", method: :get) { "Pay" }, prevented.() { page.button_to("Pay", "/orders/1") }],
      "form_with" => [page.form_with(url: "/orders"), page.form_with(url: "/orders") { "Pay" }, prevented.() { page.form_with(url: "/orders") }]
    }
    check.holds("content and link helpers capture without arguments while an element and a form pass one") do
      counts = []
      capture = ->(*args) { counts << args.size; "Pay" }
      page.content_tag(:p, &capture)
      page.link_to("/orders/1", &capture)
      page.button_tag(&capture)
      page.button_to("/orders/1", method: :get, &capture)
      page.tag.div(&capture)
      page.form_with(url: "/orders", &capture)
      counts == [0, 0, 0, 0, 1, 1]
    end
    check.holds("each helper escapes the text it is given unless that text is marked as safe") do
      written = [["<b>", "&lt;b&gt;"], [buffer, "<b>"]]
      written.all? do |text, held|
        [page.content_tag(:p, text), page.tag.p(text), page.link_to(text, "/orders/1"), page.button_to(text, "/orders/1", method: :get), page.image_tag("/logo.png", alt: text)]
          .zip([">#{held}<", ">#{held}<", ">#{held}<", ">#{held}<", "alt=\"#{held}\""]).all? { |html, part| html.include?(part) && html.html_safe? }
      end
    end
    check.holds("content_tag and an element that are told not to escape give the text as it is") do
      [page.content_tag(:p, "<b>", nil, false), page.tag.p("<b>", escape: false)] == ["<p><b></p>"] * 2
    end
    check.holds("to_s of a buffer gives the buffer") { buffer.to_s.equal?(buffer) }
    check.holds("html_safe? gives true or false") { [buffer.html_safe?, buffer.dup.tap { _1.gsub!("b", "i") }.html_safe?] == [true, false] }
    check.holds("a helper that answers tag decides what image_tag and form_with give, and not what link_to gives") do
      other = view.(Module.new { def tag(*) = 7 })
      [other.image_tag("/logo.png"), other.link_to("Order", "/orders/1").class] == [7, ActiveSupport::SafeBuffer]
    end
    check.holds("a helper that answers content_tag decides what link_to gives") do
      view.(Module.new { def content_tag(*) = nil }).link_to("Order", "/orders/1").nil?
    end
    check.holds("each element gives a buffer, with content, with a block, and with neither") do
      builder = page.tag
      made = builder.public_methods(false) - %i[attributes tag_options content_tag_string]
      made.size > 100 && made.all? { |name| [builder.public_send(name), builder.public_send(name, class: nil) { nil }].all? { _1.instance_of?(ActiveSupport::SafeBuffer) } }
    end
    check.holds("a name that HTML does not have, and one that Kernel keeps private, is an element that no method of the builder answers") do
      builder = page.tag
      !builder.class.method_defined?(:price_list) && !builder.class.method_defined?(:format) && builder.format == "<format></format>"
    end
    check.holds("the block of an element decides what is in the buffer, and not what the element gives") do
      [nil, 7, page].all? { |value| page.tag.div { value }.instance_of?(ActiveSupport::SafeBuffer) }
    end
    check.holds("a write of @tag_builder decides what content_tag gives") do
      written = view.()
      written.instance_variable_set(:@tag_builder, Struct.new(:text) { def content_tag_string(*) = text }.new(7))
      written.content_tag(:p, "Paid") == 7
    end
    check.holds("raw gives what the html_safe of a value's own to_s gives") do
      text = Class.new { def html_safe = 7 }.new
      page.raw(Class.new { define_method(:to_s) { text } }.new) == 7
    end
    found.transform_values { |given| given.map(&kind) }
  end
  check.saw(**seen.transform_keys(&:to_sym))
end
