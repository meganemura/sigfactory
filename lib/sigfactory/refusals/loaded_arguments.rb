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

    # @rbs @known: Set[String]
    # @rbs @loaded: Hash[HandedNils::Taken, String]

    # @rbs texts: Hash[String, String]
    # @rbs decided: Array[Parameters::Decision]
    # @rbs refused: Array[Diagnostic]
    #: (Hash[String, String], Array[Parameters::Decision], Array[Diagnostic]) -> void
    def initialize(texts, decided, refused)
      super(texts, [], [], Set.new)
      @known = texts.keys.to_set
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
    # another such parameter hands on. The block gives what the checker says of
    # texts with something else at the places it is given.
    # @rbs calls: Array[Parameters::Call]
    # @rbs &said: (Hash[String, Array[FilteredLists::place]]) -> Array[Diagnostic]
    #: (Array[Parameters::Call]) { (Hash[String, Array[FilteredLists::place]]) -> Array[Diagnostic] } -> Array[HandedNils::Taken]
    def settled(calls, &said)
      given = @loaded.keys.filter_map { |one| (values = given(one, calls)) && [one, values] }.to_h #: Hash[HandedNils::Taken, Array[[String, Prism::Node]]]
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

    # What each call hands on for the parameter, by the file it is in, and nil
    # where a call does not show it, or none is there. A file that the check
    # says nothing of, as a Rake task, is none of the texts, and its calls count.
    # @rbs one: HandedNils::Taken
    # @rbs calls: Array[Parameters::Call]
    #: (HandedNils::Taken, Array[Parameters::Call]) -> Array[[String, Prism::Node]]?
    def given(one, calls)
      found = calls.select { _1.reached.include?(one.name) }.group_by { [_1.path, _1.line] }.flat_map do |(path, _), rows|
        values = rows.any?(&:spread) || !@known.include?(path) ? [] : handed(one, rows) #: Array[Prism::Node]
        return nil if values.size < rows.size || values.any? { _1.location.start_line != _1.location.end_line }

        values.map { [path, _1] } #: Array[[String, Prism::Node]]
      end
      found unless found.empty?
    end
  end
end
