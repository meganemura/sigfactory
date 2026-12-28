# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../redefined"
require_relative "../trees"
require_relative "app_paths"

module Sigfactory
  # Pure: the texts of the app in, the lines that run a file by a path that no
  # text settles out: the loads that Redefined cannot follow, and each
  # `require` or `require_relative` of a path that is no literal and names no
  # text. The project may run a file there whose code it made itself, and the
  # types from bodies take that code to change no type (ClosedWorld::OUTSIDE).
  # `sigfactory assumed` prints these lines, so a person can see where.
  #
  # Whether such a file holds code of the project is not asked: a text has more
  # ways to make a string than a reader can list. A require as a method object
  # (`each(&method(:require))`), under another name, by a send whose name is not
  # one symbol or string there (`send(*all)`), by a `super`, or in the code of a
  # string is not found, and neither is an `autoload` of a computed path.
  # It knows Prism and nothing of files.
  module ComputedFiles
    REQUIRES = %i[require require_relative].freeze #: Array[Symbol]
    SENDS = %i[send __send__ public_send].freeze #: Array[Symbol]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[[String, Integer]]
    def self.of(texts)
      loads = Redefined.from_bodies(on: false) { Redefined.definitions(texts) }.select { _1.label.end_with?(Redefined::COMPUTED_LOAD) }.map { [_1.path, _1.line] } #: Array[[String, Integer]]
      own = nil #: Set[String]?
      defined = ->(name) { (own ||= AppPaths.defined(texts.values.map { Trees.of(_1).value })).include?(name) } #: ^(String) -> bool
      requires = texts.select { |_, text| text.match?(/\b(?:require|load)/) }.flat_map do |path, text|
        tree = Trees.of(text).value
        Trees.nodes(tree).filter_map do |node|
          given = asked(node) or next
          file = AppPaths.new(path, tree, linked: true, own: defined).placed(given)
          [path, node.location.start_line] unless file && (texts.key?(file) || texts.key?("#{file}.rb"))
        end
      end #: Array[[String, Integer]]
      templates = texts.select { |_, text| text.include?("ERB") }.flat_map do |path, text|
        Trees.nodes(Trees.of(text).value).filter_map do |node|
          next unless node.is_a?(Prism::CallNode)

          [path, node.location.start_line] if Redefined.file_template?(node, node.name, node.arguments&.arguments || [], defined)
        end
      end #: Array[[String, Integer]]
      (loads + requires + templates).uniq.sort
    end

    # The path that a require is given, nil where the text writes it whole.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def self.asked(node)
      return unless node.is_a?(Prism::CallNode)

      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      name = node.name
      if SENDS.include?(name) && ((first = given.first).is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode))
        # A send reaches the private method of any object, so its receiver says nothing.
        name = first.unescaped.to_sym
        given = given.drop(1)
        sent = true
      elsif node.receiver && !node.receiver.is_a?(Prism::SelfNode) && node.receiver&.slice&.delete_prefix("::") != "Kernel"
        return
      end
      # Redefined takes a load on another receiver for none, and one into a module
      # for a definition of its own.
      runs = REQUIRES.include?(name) || (name == :load && (sent || given.size > 1))
      given.first unless !runs || given.first.is_a?(Prism::StringNode)
    end
    private_class_method :asked
  end
end
