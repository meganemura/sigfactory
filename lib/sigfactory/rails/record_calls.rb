# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # The calls that stand on what a polymorphic belongs_to gives, for a rename
  # tool. Nothing types such a reader, since the row names the class, yet
  # Active Record keeps only a record there: it finds the class of the stored
  # name by its table, and for an object that code assigns it asks the class
  # for `primary_key` and `polymorphic_name` before it keeps the object, which
  # no class but a model answers. So `comment.subject.destroy` reaches no
  # action `destroy` of a controller, and `comment.subject.title` only the
  # `title` of some model. Which models is not asked, since any may stand
  # there.
  #
  # No type comes from it. A reader typed as a bare record would have a check
  # refuse each method that only some models have, and that code is right.
  # PREMISE says what the list takes for granted, and the tool has to print it.
  #
  # Pure: the checker's calls and the texts in, the calls by name and path out.
  # It knows Prism and nothing of files, the checker, or tydy.
  module RecordCalls
    # What a list takes for granted, as a rename tool prints it.
    PREMISE = "a polymorphic belongs_to gives nil or a record of Active Record, and no library puts another object in its place" #: String

    # What Active Record asks of an object before an association keeps it, and
    # the methods behind that question. A text that spells one of them may keep
    # an object of another class there.
    ASKED = Regexp.union(%w[polymorphic_name polymorphic_class_for replace_keys raise_on_type_mismatch! inversed_from set_inverse_instance
                            association_instance_set SingularAssociation BelongsToAssociation BelongsToPolymorphicAssociation]) #: Regexp

    # Names that are common elsewhere, so they count only where Ruby writes
    # by them: `association(:subject).target = value`.
    WRITTEN = %w[target= @target @association_cache].freeze #: Array[String]

    # A call that gives a class, or its objects, a method_missing.
    MISSING = %w[method_missing delegate_missing_to].freeze #: Array[String]

    # The first text that may keep an object of another class in an
    # association, for which no call is listed. A class that answers every
    # call by itself answers Active Record's question too.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.held_open(texts)
      texts.find do |_, text|
        plain = text.scrub
        next true if plain.match?(ASKED)
        next false unless plain.include?("target") || plain.include?("@association_cache") || MISSING.any? { plain.include?(_1) }

        parsed = Trees.parse(text)
        parsed.success? ? opens?(parsed.value) : MISSING.any? { plain.include?(_1) }
      end&.first
    end

    # Whether some code writes what an association holds, or gives a class
    # methods for every name: in a `class << self`, on self or a constant,
    # in a block, or in a module, which may extend a class.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> bool
    def self.opens?(root)
      pending = [[root, true]] #: Array[[Prism::Node, bool]]
      pending.each do |node, open|
        case node
        when Prism::DefNode
          return true if node.name == :method_missing && (open || node.receiver)
        when Prism::CallNode, Prism::CallTargetNode
          return true if node.name == :target= || (open && node.name == :delegate_missing_to)
        when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
          return true if node.write_name == :target=
        when Prism::SymbolNode, Prism::StringNode
          text = node.unescaped.scrub
          return true if WRITTEN.include?(text) || MISSING.include?(text) || text.match?(/\.target\s*(?:\|\||&&)?=(?![=~])/)
        when Prism::ClassNode then open = false
        when Prism::ModuleNode, Prism::SingletonClassNode, Prism::BlockNode, Prism::LambdaNode then open = true
        end
        pending.concat(node.compact_child_nodes.map { [_1, open] })
      end
      false
    end
    private_class_method :opens?

    # The calls whose receiver is a call of one of the readers, by the name
    # and the path, each as the line and the column it starts at, in
    # characters. Two calls of a name may start at one place, as in
    # `tag.subject.close.close`, and there each has to stand on a reader.
    # @rbs files: Array[Hash[String, untyped]] -- the checker's calls of each text
    # @rbs readers: Set[String] -- the readers as the checker names them
    # @rbs texts: Hash[String, String] -- each text as the checker read it
    #: (Array[Hash[String, untyped]], Set[String], Hash[String, String]) -> Hash[String, Hash[String, Array[[Integer, Integer]]]]
    def self.found(files, readers, texts)
      listed = {} #: Hash[String, Hash[String, Array[[Integer, Integer]]]]
      files.each do |file|
        path = file.fetch("path") #: String
        reads = Array(file["calls"]).group_by { range(_1) }.select { |_, calls| calls.all? { reads?(_1, readers) } } #: Hash[Array[untyped], untyped]
        next if reads.empty?

        places = Hash.new { |hash, key| hash[key] = [] } #: Hash[[String, [Integer, Integer]], Array[bool]]
        nodes = [Trees.parse(texts.fetch(path)).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode)

          at = [node.location.start_line, node.location.start_character_column] #: [Integer, Integer]
          receiver = node.receiver&.location
          places[[node.name.to_s, at]] << (!receiver.nil? && reads.key?([receiver.start_line, receiver.start_character_column, receiver.end_line, receiver.end_character_column]))
        end
        places.select { |_, stands| stands.all? }.each_key { |name, at| ((listed[name] ||= {})[path] ||= []) << at }
      end
      listed.sort.to_h.transform_values { |paths| paths.sort.to_h.transform_values(&:sort) }
    end

    # Whether the call reaches nothing but the readers. A call on a value that
    # may be nil is followed past the nil, where the call raises or is not made.
    # @rbs call: Hash[String, untyped]
    # @rbs readers: Set[String]
    #: (Hash[String, untyped], Set[String]) -> bool
    def self.reads?(call, readers)
      told = call["past_nil"] || call
      reached = Array(told["method_decls"])
      told["kind"] == "typed" && !reached.empty? && reached.all? { readers.include?(_1) }
    end
    private_class_method :reads?

    # @rbs call: Hash[String, untyped]
    #: (Hash[String, untyped]) -> Array[untyped]
    def self.range(call) = [*call.fetch("start").values_at("line", "column"), *call.fetch("end").values_at("line", "column")]
    private_class_method :range
  end
end
