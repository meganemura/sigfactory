# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Where a mailer looks for the page of a mail, when the call of `mail` does
  # not say it. The folder is the mailer's own path, unless a text moves it for
  # every mail: `default template_path: "notices"`, or a `mailer_name` of the
  # app's. It is pure: a text in, whether it may do so out. It knows Prism and
  # nothing of files or the booted app.
  module MailFolders
    OPTION = "template_path" #: String
    # A name that the app gives a mailer, and the methods with which a mailer
    # looks for a page.
    NAMED = /(?:\bself\.|(?<![\w.]))mailer_name\s*=(?![=~])|\bdef\s+(?:self\.)?(?:mailer_name|controller_path|each_template|collect_responses\w*)\b|:mailer_name=?(?!\w)|\bmailer_name:/ #: Regexp

    # Whether the text moves the pages of a mailer for mails that name no
    # folder. A folder that stands in a call of `mail` is that mail's alone.
    # @rbs text: String
    #: (String) -> bool
    def self.moved?(text)
      return true if text.scrub.match?(NAMED)
      return false unless text.include?(OPTION)

      pending = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        return true if (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped.scrub == OPTION

        parts = node.compact_child_nodes
        if node.is_a?(Prism::CallNode) && node.name == :mail && node.receiver.nil?
          pairs = (node.arguments&.arguments || []).flat_map { |one| one.is_a?(Prism::KeywordHashNode) || one.is_a?(Prism::HashNode) ? one.elements : [one] }
          values = pairs.map { |pair| pair.is_a?(Prism::AssocNode) ? pair.value : pair } #: Array[Prism::Node]
          parts = [*values, node.block].compact
        end
        pending.concat(parts)
      end
      false
    end

    # Whether a text that sends mail writes into a hash by a key that it
    # computes: that key may be the folder's. `headers["X-#{name}"] = value`
    # names a header of the mail and nothing else.
    # @rbs text: String
    #: (String) -> bool
    def self.computed?(text)
      return false unless text.match?(/\bmail\b/)

      pending = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        return true if node.is_a?(Prism::AssocNode) && (node.key.is_a?(Prism::InterpolatedStringNode) || node.key.is_a?(Prism::InterpolatedSymbolNode))
        return true if node.is_a?(Prism::CallNode) && %i[[]= store].include?(node.name) && !headers?(node.receiver) && !spelled?(node.arguments&.arguments&.first)

        pending.concat(node.compact_child_nodes)
      end
      false
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.headers?(node) = node.is_a?(Prism::CallNode) && node.receiver.nil? && node.name == :headers

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.spelled?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) || node.is_a?(Prism::IntegerNode)

    private_class_method :headers?, :spelled?
  end
end
