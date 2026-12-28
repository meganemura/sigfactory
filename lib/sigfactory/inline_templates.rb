# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "erb"
require_relative "trees"

module Sigfactory
  # The templates that a class of the app writes in its own body, as
  # view_component takes them:
  #
  #     class PriceComponent < ViewComponent::Base
  #       erb_template <<~ERB
  #         <b><%= amount(order) %></b>
  #       ERB
  #     end
  #
  # No check reads the Ruby in such a string, and it runs on an object of the
  # class, so it may call what is private there. It is given to the readers
  # of the app's other code as a template file that the check leaves out.
  #
  # The last word of the method names the language by the word in front of it
  # (`slim_template`). Another library's method of such a name costs a read
  # and claims nothing.
  #
  # It is pure: texts in, texts out. It knows Prism and nothing of Steep or
  # files.
  module InlineTemplates
    HINT = /\b(?:erb|haml|slim|jbuilder|builder)_template\b/ #: Regexp
    NAME = /\A(erb|haml|slim|jbuilder|builder)_template\z/ #: Regexp

    # A file read by ERB can be outside the folders that a gem loads.
    # Give its compiled Ruby to the same readers as a loaded Ruby file.
    # Keep the raw file too, for the readers of its original text.
    # @rbs texts: Hash[String, String]
    # @rbs pages: Hash[String, String]
    #: (Hash[String, String], Hash[String, String]) -> Hash[String, String]
    def self.files(texts, pages)
      return {} unless texts.any? do |path, text|
        next false unless path.end_with?(".rb") && text.valid_encoding? && text.include?("ERB")

        Trees.nodes(Trees.parse(text).value).any? do |node|
          next false unless node.is_a?(Prism::CallNode) && node.name == :new && node.receiver&.slice&.delete_prefix("::") == "ERB"

          first = node.arguments&.arguments&.first
          first.is_a?(Prism::CallNode) && first.name == :read && first.receiver&.slice&.delete_prefix("::") == "File"
        end
      end

      found = {} #: Hash[String, String]
      pages.each do |path, text|
        next unless text.valid_encoding?

        key = "ERB/#{path}.rb"
        key += ".rb" while texts.key?(key) || found.key?(key)
        found[key] = ERB.new(text).src
      rescue ArgumentError, EncodingError
        next
      end
      found
    end

    # The template of each such call, by a path that names the file, the
    # line, and the language.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.texts(texts)
      found = {} #: Hash[String, String]
      texts.each do |path, text|
        next unless text.valid_encoding? && text.match?(HINT)

        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          kind = node.name.name[NAME, 1] if node.is_a?(Prism::CallNode)
          next unless kind && node.is_a?(Prism::CallNode)

          (node.arguments&.arguments || []).each { |given| (found["#{path}:#{node.location.start_line}.#{kind}"] ||= +"") << written(given) if string?(given) }
        end
      end
      found
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.string?(node) = node.is_a?(Prism::StringNode) || node.is_a?(Prism::InterpolatedStringNode)
    private_class_method :string?

    # What the string holds. A part that the run fills in is Ruby of the file
    # itself, which the check reads there.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String
    def self.written(node)
      case node
      when Prism::StringNode then node.unescaped
      when Prism::InterpolatedStringNode then node.parts.map { written(_1) }.join
      else ""
      end
    end
    private_class_method :written
  end
end
