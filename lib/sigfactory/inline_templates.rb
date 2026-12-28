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

    # A computed file name need not end in .erb or lie on the load path.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.reads_files?(texts)
      texts.any? do |path, text|
        next false unless path.end_with?(".rb") && text.valid_encoding? && text.include?("ERB")

        Trees.nodes(Trees.parse(text).value).any? do |node|
          next false unless node.is_a?(Prism::CallNode) && node.name == :new && node.receiver&.slice&.delete_prefix("::") == "ERB"

          first = node.arguments&.arguments&.first
          first.is_a?(Prism::CallNode) && %i[read binread].include?(first.name) && first.receiver&.slice&.delete_prefix("::") == "File"
        end
      end
    end

    # Let ERB decide what runs. If it emits the entire input as one
    # literal there is no embedded Ruby to read.
    #: (String) -> String?
    def self.compiled(text)
      return unless text.valid_encoding? && !text.empty? && !text.include?("\0")

      code = ERB.new(text).src
      code unless code.b.include?(text.b.dump)
    rescue ArgumentError, EncodingError
      nil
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
