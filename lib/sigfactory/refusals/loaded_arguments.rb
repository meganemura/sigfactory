# frozen_string_literal: true
# rbs_inline: enabled

require_relative "handed_nils"

module Sigfactory
  # The nil of a record with no row in a def whose every caller hands it a
  # record that a query loaded:
  #
  #     order.line_items.map { |line| line_json(line) }
  #
  #     def line_json(line) = { sku: line.sku, price: line.unit_price.cents }
  #
  # Where some text of the app puts a new record into `line_items`, the type of
  # `line` says that it may have no row, and the check refuses the column that
  # is nil until then. The check reads the association itself as a query loaded
  # it (KeptInMemory), so it does the same here: where each call gives the
  # parameter a loaded record, `edits` writes one in place of the parameter's
  # reads, and the checker says what is left of its refusals. A caller with
  # `LineItem.new` keeps the finding, and so does a misspelled call.
  #
  # It is pure, as HandedNils is, whose reading of defs and callers it shares.
  # It knows Prism and nothing of Steep or files.
  class LoadedArguments < HandedNils
    # A method in the signatures that a check reads alone. The queries of a
    # model may have no type, so none of them says "a record of the table".
    LOADED = "_sigfactory_loaded" #: String

    # Another one, whose value says whether a record has a row: no String has
    # a method of the name LOADED, and neither has nil, so a call of it on the
    # value has the checker say which of them it is, and nothing where it knows
    # no type of the record. The record with no row gives a String or nil, for
    # a loaded one goes wherever it does.
    ROW = "_sigfactory_row" #: String
    SAID = /\AType `::String` does not have method `#{LOADED}`/ #: Regexp

    # @rbs @loaded: Hash[HandedNils::Taken, String]

    # @rbs texts: Hash[String, String]
    # @rbs decided: Array[Parameters::Decision]
    # @rbs refused: Array[Diagnostic]
    #: (Hash[String, String], Array[Parameters::Decision], Array[Diagnostic]) -> void
    def initialize(texts, decided, refused)
      super(texts, [], [], Set.new)
      # Ruby calls these by another name than the def's: Rails runs a job by its
      # class, `new` runs initialize, and an assignment is no call to look at.
      decided = decided.select { |row| row.method.delete_prefix("self.").match?(/\A\w+[?!]?\z/) && !%w[initialize perform].include?(row.method) }
      @loaded = {}
      rows = decided.filter_map { |row| (record = LoadedArguments.record(row.type)) && [row, record] } #: Array[[Parameters::Decision, String]]
      by_path = refused.group_by(&:path)
      rows.group_by(&:last).each do |record, pairs|
        named = pairs.map { |row, _| Regexp.escape(row.method.delete_prefix("self.")) }.uniq
        texts.each do |path, text|
          next unless text.match?(/\bdef\s+(?:self\.)?(?:#{named.join("|")})(?!\w)/)

          found_in(path, by_path.fetch(path, []), pairs.map(&:first)).each { @loaded[_1] = record }
        end
      end
    end

    # The text of a model's signature file with these methods.
    # @rbs text: String
    #: (String) -> String
    def self.signed(text)
      text.gsub(/^(class|interface) (::[\w:]+)(?: < .*)?\n/) do
        line, record = $&.to_s, $2.to_s
        next "#{line}  def #{ROW}: () -> ::String?\n" if record.end_with?("::_Unsaved")

        text.include?("#{record}::_Unsaved") ? "#{line}  def self.#{LOADED}: () -> #{record}\n  def #{ROW}: () -> ::String\n" : line
      end
    end

    # The class of the one record that a type gives where it may have no row.
    # @rbs type: String?
    #: (String?) -> String?
    def self.record(type)
      arms = type ? Results.arms(type).map { _1.delete_prefix("(").delete_suffix(")") } : [] #: Array[String]
      record = arms.filter_map { _1[/\A(::[\w:]+) & \1::_Unsaved\z/, 1] }.first
      record if record && (arms - [record, "#{record} & #{record}::_Unsaved"]).empty?
    end

    # The refused parameters that hold a loaded record at each caller, or what
    # another such parameter hands on. Every call of the def's name counts, on
    # any receiver, since the checker may name another method for it, or none,
    # where a class hands it on to an object. unread are the app's other
    # texts, which nobody asks what they hand on. The block gives what the checker says of
    # texts with something else at the places it is given.
    # @rbs unread: Hash[String, String]
    # @rbs &said: (Hash[String, Array[FilteredLists::place]]) -> Array[Diagnostic]
    #: (Hash[String, String]) { (Hash[String, Array[FilteredLists::place]]) -> Array[Diagnostic] } -> Array[HandedNils::Taken]
    def settled(unread, &said)
      written = calls(@loaded.keys.map { called(_1) }.to_set, unread)
      given = @loaded.keys.filter_map { |one| (values = given(one, written)) && [one, values] }.to_h #: Hash[HandedNils::Taken, Array[[String, Prism::Node]]]
      held = @loaded.keys & given.keys
      return [] if held.none?(&:refused)

      asked = given.values.flatten(1).uniq { |path, value| [path, value.location.start_offset] }
      places = asked.group_by(&:first).transform_values { |rows| rows.map { |_, value| FilteredLists.over(value.location, "(#{value.slice}.#{ROW}.#{LOADED};#{value.slice})") } }
      answers = yield(places).select { _1.message.match?(SAID) }.uniq { [_1.path, _1.line, _1.column] }.map { [_1.path, _1.line] }.tally
      # Each value of a line has to be a loaded one, since a line is all that
      # the checker's words name for sure.
      by_line = asked.group_by { |path, value| [path, value.location.start_line] }
      loaded = by_line.select { |line, rows| answers.fetch(line, 0) >= rows.size }.keys.to_set
      loop do
        reads = held.flat_map { |one| one.reads.map { [one.path, _1.location.start_offset, _1.location.end_offset, @loaded.fetch(one)] } }.to_set #: Set[[String, Integer, Integer, String]]
        left = held.select do |one|
          given.fetch(one).all? { |path, value| loaded.include?([path, value.location.start_line]) || reads.include?([path, value.location.start_offset, value.location.end_offset, @loaded.fetch(one)]) }
        end
        return left.select(&:refused) if left.size == held.size

        held = left
      end
    end

    # A record of the table in place of each read of the parameter.
    # @rbs one: HandedNils::Taken
    #: (HandedNils::Taken) -> Array[FilteredLists::place]
    def edits(one) = one.reads.map { FilteredLists.over(_1.location, "#{@loaded.fetch(one)}.#{LOADED}") }

    private

    # The name that a call of the parameter's def has.
    # @rbs one: HandedNils::Taken
    #: (HandedNils::Taken) -> String
    def called(one) = one.name[/\w+[?!]?\z/].to_s

    # The calls of each name, by the file they are in, and nil for a name that
    # a text nobody asks may call, or a `super` in a def of it. A call with no
    # argument runs no def that has to have one.
    # @rbs names: Set[String]
    # @rbs unread: Hash[String, String]
    #: (Set[String], Hash[String, String]) -> Hash[String, Array[[String, Prism::CallNode]]?]
    def calls(names, unread)
      found = names.to_h { [_1, []] } #: Hash[String, Array[[String, Prism::CallNode]]?]
      spelled = /(?<!\w)(?:#{names.map { Regexp.escape(_1) }.join("|")})(?!\w)/
      unread.each_value { |text| text.scan(spelled) { found[$&.to_s] = nil } }
      @texts.each do |path, text|
        next unless text.match?(spelled)

        waiting = [[tree(path), nil]] #: Array[[Prism::Node, String?]]
        while (node, inside = waiting.pop)
          case node
          when Prism::DefNode then inside = node.name.to_s
          when Prism::SuperNode, Prism::ForwardingSuperNode then found[inside] = nil if inside && names.include?(inside)
          when Prism::CallNode then found[node.name.to_s]&.push([path, node]) if node.arguments
          end
          node.compact_child_nodes.each { waiting << [_1, inside] }
        end
      end
      found
    end

    # What each call hands on for the parameter, by the file it is in, and nil
    # where a call does not show it, or none is there.
    # @rbs one: HandedNils::Taken
    # @rbs written: Hash[String, Array[[String, Prism::CallNode]]?]
    #: (HandedNils::Taken, Hash[String, Array[[String, Prism::CallNode]]?]) -> Array[[String, Prism::Node]]?
    def given(one, written)
      calls = written[called(one)]
      return if calls.nil? || calls.empty?

      calls.map do |path, call|
        value = value_in(one, call) unless splat?(call)
        return nil if value.nil? || value.location.start_line != value.location.end_line

        [path, value] #: [String, Prism::Node]
      end
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def splat?(call)
      (call.arguments&.arguments || []).any? do |one|
        one.is_a?(Prism::SplatNode) || one.is_a?(Prism::ForwardingArgumentsNode) || (one.is_a?(Prism::KeywordHashNode) && one.elements.any?(Prism::AssocSplatNode))
      end
    end
  end
end
