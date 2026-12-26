# frozen_string_literal: true
# rbs_inline: enabled

require "date"
require "yaml"

module Sigfactory
  module DataShapes
    # A YAML text in, the value that every loader of Psych gives for it out,
    # or Unread with the reason. The app may load the file in a way this does
    # not know, so a text that two loaders read differently is not read: a
    # tag (an object of a class, or a type that the app registered), ERB,
    # several documents, and no document. It builds no object of the app's.
    module YamlText
      class Unread < StandardError
      end

      #: (String, ?symbolize_names: bool) -> untyped
      def self.read(text, symbolize_names: false)
        raise Unread, "the text holds ERB, which is run before YAML reads it" if text.include?("<%")

        documents = Psych.parse_stream(text).children
        raise Unread, "the text holds #{documents.size} documents and not one" unless documents.size == 1

        walk(documents.fetch(0), [])
        # Date and Time are for loaders that permit them. The others raise,
        # and then there is no value for a type to be wrong about.
        YAML.safe_load(text, permitted_classes: [Symbol, Date, Time], aliases: true, symbolize_names:)
      rescue Psych::Exception => e
        raise Unread, "YAML does not read the text: #{e.class}"
      end

      # Refuses a tag, and an alias inside what it names, which would make a
      # value that holds itself.
      #: (untyped, Array[String]) -> void
      def self.walk(node, around)
        line = node.start_line.to_i + 1
        tag = node.tag if node.respond_to?(:tag)
        raise Unread, "line #{line} has the tag #{tag}" if tag
        raise Unread, "line #{line} names a value from inside it" if node.is_a?(Psych::Nodes::Alias) && around.include?(node.anchor)

        inside = node.respond_to?(:anchor) && node.anchor ? around + [node.anchor] : around
        node.children&.each { walk(_1, inside) }
      end
      private_class_method :walk
    end
  end
end
