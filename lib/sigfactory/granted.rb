# frozen_string_literal: true
# rbs_inline: enabled

require "set"

module Sigfactory
  # The types that a place would have if a doubt of sigfactory's were
  # settled, for `sigfactory untyped --if`. A guard keeps a type back since
  # somebody may call, write, or replace something no text shows. Here such a
  # doubt is a condition with a name: once the rounds have settled, they go
  # on with the conditions granted, and a place that gets a type then has it
  # under the conditions it met, alone or through what it reads.
  #
  # Nothing of this is written: no signature, no kept decision, no count of
  # what has a type. While no run is on, every question here answers no, so
  # the other commands decide as they do without this file.
  #
  # One kind of doubt is never granted: a line of the app's own text that may
  # do it, such as a call of the name on a value the checker does not know.
  # It may well do what is feared, and among the types measured under
  # conditions every wrong one stood on it.
  #
  # It reads doubts by the words of their reasons, which is enough for a
  # list that nobody counts on. It knows no files and no checker, and it
  # requires no file of the rules, since each of them asks it.
  module Granted
    # The reasons that say what somebody else may do.
    DOUBT = /may (?:be |call|run|build|make|join|replace|answer|hand|forward|reach|change|give)|names it, and|names its method|names the method|defines it again|takes the name of what it calls|and something may call|can store other values|does not settle|does not follow|writes @\w+ on an object|does not read that file|whose code may build it|holds it|hands .* on/ #: Regexp

    # The doubt that a line of the app's own holds, which is never granted: a
    # call of the name, or a hash of params that spells it as a key.
    OWN = /\Aanother object's|receiver the checker does not know|\Aa hash may hand it to/ #: Regexp

    # How many doubts about one method are granted at the most.
    MOST = 60 #: Integer

    # A place with the type it has under its conditions, all of which it needs.
    Row = Data.define(
      :place, #: String
      :type, #: String
      :conditions #: Array[String]
    )

    # What one run granted: each condition with the places that met it.
    class Run
      # @rbs @seen: Hash[String, Set[String]]
      # @rbs @base: Results::Decisions?
      # @rbs @on: bool
      # @rbs @found: Array[Row]

      # Whether the calls of Ruby itself are granted for the method at hand.
      attr_accessor :ruby #: bool

      #: () -> void
      def initialize
        @seen = {}
        @base = nil
        @on = false
        @ruby = false
        @found = []
      end

      # The places that have a type under conditions, once the rounds are over.
      attr_reader :found #: Array[Row]

      # Whether the conditions are granted by now.
      #: () -> bool
      def on? = @on

      # From here on the conditions are granted. The decisions are what
      # stands with no condition.
      # @rbs base: Results::Decisions
      #: (Results::Decisions) -> void
      def start(base)
        @base = base
        @on = true
      end

      # Whether a doubt is granted, noted with the place that met it.
      # @rbs why: String?
      # @rbs place: String
      #: (String?, String) -> bool
      def ok?(why, place)
        return false unless @on && why.to_s.match?(DOUBT)

        name = Granted.condition(why.to_s)
        return false if name.match?(OWN)

        (@seen[name] ||= Set.new) << place
        true
      end

      # Notes a condition that a method's parameters needed.
      # @rbs name: String
      # @rbs place: String
      #: (String, String) -> void
      def met(name, place)
        (@seen[name] ||= Set.new) << place
      end

      # Finds the places with a type under conditions, and the conditions of each:
      # the ones it met, and the ones of every place it reads that has its
      # type under conditions too. The links are the ledger's, which are
      # wider than what the type flows from, so a place may name a condition
      # that it does not need, and never leaves out one that the ledger sees.
      # @rbs found: Results::Decisions
      # @rbs ledger: Array[Ledger::Row]
      # @rbs lines: ^(String, Integer) -> Array[String] -- the places a line of a def decides
      #: (Results::Decisions, Array[Ledger::Row], ^(String, Integer) -> Array[String]) -> Array[Row]
      def answer(found, ledger, lines)
        base = @base or return @found
        types = Granted.types(found)
        before = Granted.types(base)
        gained = types.select { |place, type| type && before.key?(place) && before[place].nil? }
        reasons = Granted.reasons(base)
        own = Hash.new { |hash, key| hash[key] = Set.new } #: Hash[String, Set[String]]
        @seen.each do |name, places|
          places.each do |place|
            if (at = place.match(/\Aline (.+):(\d+)\z/))
              lines.call(at[1].to_s, at[2].to_i).each { own[_1] << name }
            elsif place.start_with?("holds ")
              said = "`#{place.delete_prefix("holds ")}`"
              gained.each_key { own[_1] << name if reasons[_1].to_s.include?(said) }
            elsif place.start_with?("p:") && !place.end_with?(")")
              gained.each_key { own[_1] << name if _1.start_with?("#{place}(") }
            else own[place] << name
            end
          end
        end
        deps = ledger.to_h { [_1.id, _1.deps] }
        @found = gained.map do |place, type|
          reached = Set.new([place])
          open = [place]
          until open.empty?
            deps.fetch(open.shift.to_s, []).each do |id|
              open << id if gained.key?(id) && reached.add?(id)
            end
          end
          Row.new(place:, type: type.to_s, conditions: reached.flat_map { own.key?(_1) ? own[_1].to_a : [] }.uniq.sort)
        end
      end
    end

    # The run that is on, nil for every command but `untyped --if`.
    # @rbs self.@run: Run?

    #: () -> Run?
    def self.run = @run

    # @rbs run: Run?
    #: (Run?) -> Run?
    def self.run=(run)
      @run = run
    end

    # Whether a doubt is granted in the run that is on.
    # @rbs why: String?
    # @rbs place: String
    #: (String?, String) -> bool
    def self.ok?(why, place) = run&.ok?(why, place) || false

    # A doubt as a condition a person can answer.
    # @rbs why: String
    #: (String) -> String
    def self.condition(why)
      words = why.sub(/, so sigfactory leaves .*/m, "")
      case words
      when /\ARuby itself may call a method named (\S+?),? ?(?:private or not)?\z/ then "Ruby calls `#{$1}`"
      when /\A(?:a library )?(\S+) (?:\S+\/\S+|\S+:\d+|\S+\.so) may call (\S+)\z/, /\Aa library (\S+) may call (\S+)\z/ then "#{$1} calls `#{$2}`"
      else words
      end
    end

    # The type of each place of the decisions, by its id in the ledger.
    # @rbs decisions: Results::Decisions
    #: (Results::Decisions) -> Hash[String, String?]
    def self.types(decisions) = by_place(decisions).transform_values(&:type)

    # Why each place has no type, by its id in the ledger.
    # @rbs decisions: Results::Decisions
    #: (Results::Decisions) -> Hash[String, String?]
    def self.reasons(decisions) = by_place(decisions).transform_values(&:reason)

    # @rbs decisions: Results::Decisions
    #: (Results::Decisions) -> Hash[String, Results::Decision | Results::Variable | Parameters::Decision]
    def self.by_place(decisions)
      found = {} #: Hash[String, Results::Decision | Results::Variable | Parameters::Decision]
      decisions.methods.each { found[Ledger.method_id(_1.owner, _1.name, _1.singleton)] = _1 }
      decisions.variables.each { found["v:#{_1.owner}@#{_1.name.delete_prefix("@")}"] = _1 }
      decisions.parameters.each { found["p:#{_1.owner}##{_1.method}(#{_1.parameter})"] = _1 }
      found
    end

    # The variables with the type back that a granted doubt took.
    # @rbs before: Array[Results::Variable]
    # @rbs after: Array[Results::Variable]
    #: (Array[Results::Variable], Array[Results::Variable]) -> Array[Results::Variable]
    def self.variables(before, after)
      return after unless run&.on?

      after.each_with_index.map do |row, index|
        was = before[index]
        was&.type && row.type.nil? && ok?(row.reason, "v:#{row.owner}@#{row.name.delete_prefix("@")}") ? was : row
      end
    end

    # A method without the doubts about its result that are granted.
    # @rbs method: Results::Method
    #: (Results::Method) -> Results::Method
    def self.method(method)
      return method unless run&.on?

      place = Ledger.method_id(method.owner, method.name, method.singleton)
      method = method.with(replaced: nil) if method.replaced && ok?("#{method.replaced} may answer it in a class below", place)
      method = method.with(taken: nil) if method.taken && ok?("#{method.taken} takes the object and may run it elsewhere", place)
      method
    end

    # The doubts about defs, by path and line, without the granted ones.
    # @rbs doubts: Hash[[String, Integer], String]
    #: (Hash[[String, Integer], String]) -> Hash[[String, Integer], String]
    def self.defs(doubts)
      return doubts unless run&.on?

      doubts.reject { |(path, line), why| ok?(why, "line #{path}:#{line}") }
    end

    # The parameters of some methods, each decided again without the doubt
    # that its last answer named, until it has a type or a doubt that is
    # not granted.
    # @rbs rows: Array[Parameters::Decision]
    # @rbs methods: Array[Parameters::Method]
    # @rbs calls: Array[Parameters::Call]
    # @rbs names: Array[Parameters::Name]
    # @rbs others: Hash[String, String]
    # @rbs &: (Parameters::Method, Array[Parameters::Call], Array[Parameters::Name], Hash[String, String]) -> Array[Parameters::Decision]
    #: (Array[Parameters::Decision], Array[Parameters::Method], Array[Parameters::Call], Array[Parameters::Name], Hash[String, String]) { (Parameters::Method, Array[Parameters::Call], Array[Parameters::Name], Hash[String, String]) -> Array[Parameters::Decision] } -> Array[Parameters::Decision]
    def self.parameters(rows, methods, calls, names, others)
      at = run
      return rows unless at&.on?

      by = rows.group_by { [_1.owner, _1.method] }
      methods.flat_map do |method|
        now = by.fetch([method.owner, method.name], []) #: Array[Parameters::Decision]
        asked, there, spelled, rest = method, calls, names, others
        tried = [] #: Array[String]
        MOST.times do
          row = now.find { |each| each.type.nil? && !tried.include?(each.reason.to_s) && doubt(asked, each.reason.to_s, there) } or break
          why = row.reason.to_s
          at.met(doubt(asked, why, there).to_s, "p:#{method.owner}##{method.name}")
          tried << why
          asked, there, spelled, rest = without(asked, there, spelled, rest, why)
          at.ruby = tried.any? { _1.start_with?("Ruby itself") }
          now = yield(asked, there, spelled, rest)
        end
        now
      ensure
        at.ruby = false
      end
    end

    # The condition that a parameter's reason names, nil where it is no
    # doubt or one that is never granted. The app's own call of the name on
    # a value that nobody knows is of that kind, whatever the reason says.
    # @rbs method: Parameters::Method
    # @rbs why: String
    # @rbs calls: Array[Parameters::Call]
    #: (Parameters::Method, String, Array[Parameters::Call]) -> String?
    def self.doubt(method, why, calls)
      bare = Parameters.called_as(method)
      if (at = why.match(/(?:the call at|the value passed at|resolve the call at) (\S+?):(\d+)/))
        there = calls.select { _1.name == bare && _1.path == at[1] && _1.line == at[2].to_i }
        return nil if there.any? { _1.kind != "typed" } && there.none? { _1.kind == "typed" }
        return nil if why.match?(/the value passed at|may change it or hand/)
      end
      return nil if !why.match?(DOUBT) || why.match?(/the read of it at|no call/)

      name = condition(why)
      name.match?(OWN) ? nil : name
    end

    # What a method is decided from, without what a doubt stands on.
    # @rbs method: Parameters::Method
    # @rbs calls: Array[Parameters::Call]
    # @rbs names: Array[Parameters::Name]
    # @rbs others: Hash[String, String]
    # @rbs why: String
    #: (Parameters::Method, Array[Parameters::Call], Array[Parameters::Name], Hash[String, String], String) -> [Parameters::Method, Array[Parameters::Call], Array[Parameters::Name], Hash[String, String]]
    def self.without(method, calls, names, others, why)
      bare = Parameters.called_as(method)
      method = method.with(open: nil) if method.open
      why.scan(/(\S+?):(\d+)/) do |path, line|
        names = names.reject { _1.path == path && _1.line == line.to_i }
        calls = calls.reject do |call|
          call.path == path && call.line == line.to_i && (call.name == bare ? call.kind != "typed" : call.name.match?(/send|method|call|new|allocate|clone|dup|define/))
        end
      end
      others = others.reject { true } if why.match?(/does not read that file|gave no answer/)
      [method, calls, names, others]
    end

    private_class_method :doubt, :without
  end
end
