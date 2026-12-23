# frozen_string_literal: true

# Reads the text of documents that hold each kind of node that Action Text
# has a rule for, and of kinds that it has none for. An application may
# have the gem in its bundle and load none of it.

require_relative "../../../conformance"

Contracts::Conformance.run("plain_text", plan: :required) do |check|
  require "action_text"
  require File.join(Gem.loaded_specs.fetch("actiontext").full_gem_path, "app/helpers/action_text/content_helper") unless ActionText.const_defined?(:ContentHelper)
  documents = ["", "plain", "<p>a<br>b</p>", "<ul><li>a<ol><li>b</li></ol></li></ul>", "<blockquote>a</blockquote><blockquote></blockquote>", "<h1>a</h1><div>b</div>",
    "<figure><img><figcaption>c</figcaption></figure>", "<script>a()</script><style>b</style>", "<!-- c --><b>d</b><unknown>e</unknown>",
    %(<action-text-attachment sgid="none"></action-text-attachment>)]
  classes = []
  check.observing do
    documents.each do |html|
      content = ActionText::Content.new(html)
      [content, content.fragment].each { |given| 2.times { classes |= [Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(given.to_plain_text))] } }
    end
  end
  check.saw(classes: classes.sort)
end
