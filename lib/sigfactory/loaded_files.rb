# rbs_inline: enabled
# frozen_string_literal: true

# Which of an app's files Ruby would run although nothing in their name says
# so: `load` takes a file of any name, as `load "lib/factory.rules"` does, and
# `instance_eval(File.read(path))` runs one. The caller gives the texts and the
# names. This file knows Prism and nothing of files, Rails, or Steep.
#
# The path a load gives is not followed. It may come from a constant, a folder's
# listing, or an argument, and a reader of paths misses the next spelling. The
# text of the file answers instead: whether Ruby would run it.

require "prism"
require "set"

module Sigfactory
  module LoadedFiles
    # A text of these nodes alone runs nothing: JSON and a list of words parse
    # as Ruby too.
    VALUES = [
      Prism::ProgramNode, Prism::StatementsNode, Prism::ParenthesesNode, Prism::HashNode, Prism::AssocNode, Prism::ArrayNode,
      Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode
    ].freeze #: Array[singleton(Prism::Node)]

    # Whether Ruby would run the text and it does something.
    # @rbs text: String
    #: (String) -> bool
    def self.code?(text)
      parsed = Prism.parse(text)
      return false unless parsed.success?

      left = [parsed.value] #: Array[Prism::Node]
      while (node = left.pop)
        return true unless VALUES.include?(node.class)

        left.concat(node.compact_child_nodes)
      end
      false
    end

    # The paths whose base name one of the texts spells, or a Ruby file's name
    # as `require` takes it. It is for a folder where tools write, whose files
    # are no code of the app until the app names one.
    # @rbs paths: Array[String]
    # @rbs texts: Array[String]
    #: (Array[String], Array[String]) -> Array[String]
    def self.named(paths, texts)
      return [] if paths.empty?

      names = texts.flat_map { _1.scan(/[^\s"'`\/(){}\[\],;]+/) }.to_set
      paths.select { names.include?(File.basename(_1)) || (_1.end_with?(".rb") && names.include?(File.basename(_1, ".rb"))) }
    end
  end
end
