# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "local_notes"
require_relative "../parameters"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # A list that starts as `[]` says nothing of what it will hold, so the
  # checker reads untyped from it, though each element goes in by a call that
  # the checker typed. This guesses the type of the elements from those calls
  # and has the checker read the def once more with a note that says the local
  # is an `::Array[::Line]`.
  #
  # The guess proves nothing. The note stays only where the check that read
  # it accepted every store and CollectionFlow, which follows each name of
  # the list, found no change that the type leaves out. So a store under
  # another name needs no rule here: the checker gives that name the same
  # type and refuses the store. A list with such a doubt loses its note and
  # is read as before.
  #
  # It is pure: texts and what the checker said in, notes out. It knows Prism
  # and nothing of Steep, files, or Rails.
  class FilledLists
    # @rbs @lists: Hash[String, Array[List]]
    # @rbs @notes: Hash[List, [Integer, String]]
    # @rbs @failed: Hash[List, Set[Integer]]
    # @rbs @lines: Hash[String, Hash[Integer, [String, String]]]
    # @rbs @texts: Hash[String, String]

    # A local that one statement of the def's own body sets to `[]` before
    # anything names it, and that nothing else writes.
    List = Data.define(
      :path, #: String
      :fn, #: Prism::DefNode
      :write, #: Prism::LocalVariableWriteNode
      :stores #: Array[Prism::CallNode]
    )
    class List
      #: () -> [String, Integer]
      def place = [path, fn.location.start_line]

      #: () -> [String, Integer, Integer]
      def at = [path, write.location.start_line, write.location.start_character_column]

      # Two lists with the same write are one.
      #: () -> Integer
      def hash = at.hash

      #: (untyped) -> bool
      def eql?(other) = other.is_a?(List) && at == other.at
    end

    # The calls whose arguments are the new elements. `[]=`, `insert`, and
    # `fill` are not here: each can leave a nil in a place that no call
    # names, which Ruby's signatures do not say.
    ADDS = %i[<< push append unshift prepend].freeze #: Array[Symbol]

    # The calls that put nil in the places before the one they write.
    PADS = %i[[]= insert fill].freeze #: Array[Symbol]

    # What a type of an element must not name: nothing is known of it, or it
    # has another meaning where the note is read.
    VAGUE = /\b(?<!:)(?:untyped|void|top|bot|self|instance|class)\b(?!:)|'|\bsingleton\(/ #: Regexp

    # How often a list may get a note. The types of its stores change while
    # the rounds type more, and a note that never settles would hold up the
    # rounds of every other def.
    TRIES = 4 #: Integer

    # The notes the checker is to read the next time.
    attr_reader :lines #: Hash[String, Hash[Integer, [String, String]]]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @texts = texts
      @lists = texts.to_h { |path, text| [path, text.match?(/=\s*\[\s*\]/) ? FilledLists.of(path, text) : []] }.reject { |_, found| found.empty? }
      @notes = {}
      @failed = {}
      @lines = {}
    end

    # The writes that the checker read with a note: what it says of them
    # comes from the stores and not from the literal.
    #: () -> Set[[String, Integer, Integer]]
    def noted = @notes.keys.to_set(&:at)

    # Decides from what the checker said, with the notes of the last call in
    # place, which notes the next check reads. The answer is whether they
    # changed, so that the caller checks again.
    # @rbs calls: Array[Parameters::Call]
    # @rbs doubted: ^([String, Integer]) -> bool -- whether a def reads a collection that changes in a way its type does not say
    # @rbs taken: Hash[String, Hash[Integer, [String, String]]] -- the other notes, each on a line of its own
    #: (Array[Parameters::Call], ^([String, Integer]) -> bool, Hash[String, Hash[Integer, [String, String]]]) -> bool
    def read(calls, doubted, taken)
      return false if @lists.empty?

      rows = calls.select { @lists.key?(_1.path) && ADDS.include?(_1.name.to_sym) }.group_by { [_1.path, _1.line, _1.name] } #: Hash[[String, Integer, String], Array[Parameters::Call]]
      none = {} #: Hash[Integer, [String, String]]
      notes = {} #: Hash[List, [Integer, String]]
      lines = {} #: Hash[String, Hash[Integer, [String, String]]]
      @lists.each do |path, lists|
        lists.group_by(&:place).each do |place, here|
          doubt = doubted.call(place)
          wanted = here.filter_map do |list|
            given = list.stores.map { elements(rows, list, _1) }
            failed = @failed[list] ||= Set.new
            failed << given.hash if doubt && @notes.key?(list)
            next if failed.size >= TRIES || failed.include?(given.hash)

            type = FilledLists.type(given.compact) if given.all? { |one| one } && !given.empty?
            [list, type] if type #: [List, String]?
          end
          free = open_lines(path, here.first&.fn, taken.fetch(path, none), wanted.map { |list, _| list.write.name.to_s })
          next if free.size < wanted.size

          wanted.zip(free).each do |(list, type), line|
            next unless list && type && line

            notes[list] = [line, type]
            (lines[path] ||= {})[line] = [list.write.name.to_s, "::Array[#{type}]"]
          end
        end
      end
      changed = lines != @lines
      @notes = notes
      @lines = lines
      changed
    end

    # The notes of two rules, where a name of a def takes the one of this
    # rule: each says what the whole of its list holds.
    # @rbs others: Hash[String, Hash[Integer, [String, String]]]
    #: (Hash[String, Hash[Integer, [String, String]]]) -> Hash[String, Hash[Integer, [String, String]]]
    def with(others)
      return others if @lines.empty?

      spans = @notes.keys.group_by(&:path)
      kept = others.to_h do |path, notes|
        own = spans.fetch(path, [])
        [path, notes.reject { |line, (name, _)| own.any? { |list| list.write.name.to_s == name && (list.fn.location.start_line..list.fn.location.end_line).cover?(line) } }]
      end
      kept.merge(@lines) { |_, one, other| one.merge(other) }
    end

    # The lists of a text that the rule reads.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Array[List]
    def self.of(path, text)
      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[List]
      defs = [] #: Array[Prism::DefNode]
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        defs << node if node.is_a?(Prism::DefNode)
      end
      # A def is named by its first line, so two on one line are one here.
      alone = defs.group_by { _1.location.start_line }.values.select(&:one?).flatten
      alone.each do |fn|
        body = fn.body
        next unless body.is_a?(Prism::StatementsNode) && !fn.slice.include?("@type")

        body.body.each do |step|
          next unless step.is_a?(Prism::LocalVariableWriteNode) && (value = step.value).is_a?(Prism::ArrayNode) && value.elements.empty?
          next unless step.name.match?(LocalNotes::NAME) && LocalNotes.written_first?(fn, step.name) && !LocalNotes.settled(fn).include?(Reassigned::ANY)
          next unless LocalNotes.written(body).one? { _1.name == step.name }

          stores = [] #: Array[Prism::CallNode]
          pads = false
          LocalNotes.each_node(body) do |each|
            next unless each.is_a?(Prism::CallNode) && (on = each.receiver).is_a?(Prism::LocalVariableReadNode) && on.name == step.name

            stores << each if ADDS.include?(each.name)
            pads = true if PADS.include?(each.name)
          end
          found << List.new(path:, fn:, write: step, stores:) unless stores.empty? || pads
        end
      end
      found
    end

    # The type of the elements from the types that the stores were given, nil
    # where it says too little.
    # @rbs given: Array[Array[String]]
    #: (Array[Array[String]]) -> String?
    def self.type(given)
      arms = given.flatten.flat_map { Results.arms(_1) }.map do |arm|
        _, name = Results::LITERAL_CLASSES.find { |form, _| arm.match?(form) }
        name || arm
      end
      type = Results.union(arms)
      type unless type.empty? || type.match?(VAGUE)
    end

    private

    # The types one store was given, nil where the checker did not say them,
    # or said them of two calls that a line and a name do not tell apart.
    # @rbs rows: Hash[[String, Integer, String], Array[Parameters::Call]]
    # @rbs list: List
    # @rbs store: Prism::CallNode
    #: (Hash[[String, Integer, String], Array[Parameters::Call]], List, Prism::CallNode) -> Array[String]?
    def elements(rows, list, store)
      found = rows.fetch([list.path, store.location.start_line, store.name.to_s], [])
      return unless found.one? && (row = found.first) && row.spread.nil? && row.keywords.empty? && !row.arguments.empty?

      types = row.arguments.map(&:last)
      types unless types.any? { _1.match?(VAGUE) }
    end

    # The lines of a def where a note can go, without those of other notes.
    # A note of another rule on one of these names makes way.
    # @rbs path: String
    # @rbs fn: Prism::DefNode?
    # @rbs taken: Hash[Integer, [String, String]]
    # @rbs names: Array[String]
    #: (String, Prism::DefNode?, Hash[Integer, [String, String]], Array[String]) -> Array[Integer]
    def open_lines(path, fn, taken, names)
      return [] unless fn && !names.empty?

      LocalNotes.open_lines(fn, @texts.fetch(path).lines).reject { |line| (note = taken[line]) && !names.include?(note.first) }
    end
  end
end
