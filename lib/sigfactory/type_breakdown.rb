# frozen_string_literal: true
# rbs_inline: enabled

require "rbs"
require "set"
require_relative "assigned"
require_relative "init"
require_relative "interface_only"
require_relative "interfaces"
require_relative "needs"
require_relative "open_type"
require_relative "outline"
require_relative "stats"
require_relative "workspace"

module Sigfactory
  # Pure: the app's Ruby texts and signature texts in, how many results,
  # parameters, and instance variables of the texts have which kind of type
  # out. The command and the public page both count here, so that they
  # cannot say two things of one app. It asks no checker, and it knows
  # nothing of which calls or contracts have been verified.
  class TypeBreakdown
    # The place or the name of a parameter.
    # @rbs!
    #   type slot = [String, Integer | String | nil]

    # @rbs @methods: Hash[String, Set[Set[slot]]]
    # @rbs @forwarding: Set[String]
    # @rbs @delegates: Set[String]
    # @rbs @blockless: Set[String]
    # @rbs @variables: Set[[String, Symbol]]

    # The folders whose code is the app's own: the ones that init has the
    # checker read. What a setting adds, such as db/ in a Rails app, is not
    # among them, so the counts of two releases with other defaults stay
    # comparable.
    # @rbs patterns: Array[String] -- the ones of the facts' inputs
    #: (Array[String]) -> Array[String]
    def self.folders(patterns) = Init::CHECKED + Init.autoloaded(patterns)

    UNKNOWN = RBS::Types::Bases::Any.new(location: nil) #: RBS::Types::Bases::Any
    KINDS = { results: "results", parameters: "parameters", ivars: "instance variables" }.freeze #: Hash[Symbol, String]

    # What each place has, apart: a class, an interface, `void`, and
    # `untyped` say different things of a value, so no two of them are added.
    # @rbs row: Hash[Symbol, untyped] -- one kind of what measure gives
    #: (Hash[Symbol, untyped]) -> Hash[String, Integer]
    def self.parts(row)
      typed, interface, total = row.values_at(:typed, :interface, :total)
      void = row.fetch(:void, 0)
      { "class_or_value" => typed - void, "interface" => interface, "void" => void, "untyped" => total - typed - interface, "total" => total }
    end

    # The words of those counts. The untyped places whose signature says what
    # the code may ask of the value (OpenType) stay among the untyped ones.
    # @rbs row: Hash[Symbol, untyped]
    #: (Hash[Symbol, untyped]) -> String
    def self.said(row)
      hinted = row.fetch(:hinted, 0)
      hinted.zero? ? words(parts(row)) : "#{words(parts(row))} (#{hinted} with a hint)"
    end

    # What a run ends with, in one line, or nil where no place was counted.
    # A run with no diagnostics says nothing of a call on an untyped value,
    # and this line is where a reader learns how many places that may be.
    # @rbs report: Hash[Symbol, untyped]
    #: (Hash[Symbol, untyped]) -> String?
    def self.line(report)
      row = report[:total] or return
      parts = parts(row)
      return if parts.fetch("total").zero?

      text = "types of #{parts.fetch("total")} #{parts.fetch("total") == 1 ? "place" : "places"}: #{said(row)}"
      parts.fetch("untyped").zero? ? text : "#{text}; calls on an untyped value are not checked (sigfactory untyped lists why it has no type)"
    end

    # The same by kind of place, as `sigfactory stats` prints it.
    # @rbs report: Hash[Symbol, untyped]
    #: (Hash[Symbol, untyped]) -> String
    def self.table(report)
      row = report[:total] or return "Types: N/A (#{report[:reason]})\n"
      parts = parts(row)
      return "Types: N/A (no results, parameters, or instance variables in these files)\n" if parts.fetch("total").zero?

      rows = KINDS.map { |kind, name| "  #{name}: #{said(report.fetch(kind))}\n" }
      "Types: #{said(row)} (#{parts.fetch("total")} #{parts.fetch("total") == 1 ? "declared place" : "declared places"})\n#{rows.join}"
    end

    # The counts for a program: all places, then each kind.
    # @rbs report: Hash[Symbol, untyped]
    #: (Hash[Symbol, untyped]) -> Hash[String, untyped]
    def self.to_h(report)
      return { "reason" => report[:reason] } unless report[:total]

      counts = ->(row) { parts(row).merge("untyped_with_hint" => row.fetch(:hinted, 0)) }
      counts.(report.fetch(:total)).merge(KINDS.to_h { |kind, name| [name.tr(" ", "_"), counts.(report.fetch(kind))] })
    end

    # @rbs parts: Hash[String, Integer]
    #: (Hash[String, Integer]) -> String
    def self.words(parts) = parts.except("total").map { |name, count| "#{count} #{name.tr("_", " ")}" }.join(", ")

    # @rbs files: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(files)
      @methods = Hash.new { |hash, key| hash[key] = Set.new }
      @delegates = Set.new
      files.each_value do |text|
        Outline.delegations(text, hooks: Workspace::HOOKS).each { |owner, name, *| @delegates << "#{owner.delete_prefix("::")}##{name}" }

        Outline.of(text, hooks: Workspace::HOOKS).each do |ns|
          ns.defined_methods.each do |method|
            name = ns.name.delete_prefix("::") + (method.singleton ? "." : "#") + method.name
            @methods[name] << parameter_keys(method.parameters)
          end
        end
      end
      @forwarding = Set.new
      @blockless = Needs.defs(files).filter_map do |key, defs|
        params = defs.first&.node&.parameters
        if defs.size == 1 && params && params.compact_child_nodes.size == 1 && params.keyword_rest.is_a?(Prism::ForwardingParameterNode)
          @forwarding << key.delete_prefix("::")
        end
        key.delete_prefix("::") if defs.none? { Interfaces.takes_block?(_1.node) }
      end.to_set
      @variables = Set.new
      code = Assigned::Code.new(files)
      [code.classes, code.modules].each do |bodies|
        bodies.each do |owner, body|
          body.defs.each_value do |definition|
            Assigned::Code.writes(definition.node).each do |variable|
              @variables << [owner.delete_prefix("::"), variable]
            end
          end
        end
      end
    end

    # The counts of each kind of place and of all, as the samples of the
    # page hold them. "typed" holds what no caller reads (`void`) too, and
    # leaves out what is known only by the methods it needs ("interface").
    # @rbs signatures: Array[String]
    # A work list needs the very places counted as untyped, including
    # definitions the rounds never visited. A nil slot denotes a result.
    #: (Array[String]) ?{ (String, slot?) -> void } -> Hash[Symbol, untyped]
    def measure(signatures, &missing)
      return unavailable("no generated RBS") if signatures.empty?

      methods = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[untyped]]
      variables = {} #: Hash[[String, Symbol], untyped]
      returns = Set.new #: Set[String]
      needing = Set.new #: Set[String]
      hinting = Set.new #: Set[String]
      signatures.each do |text|
        _, _, declarations = RBS::Parser.parse_signature(text)
        Stats.collect_typed(declarations, [], returns, needing, hinting)
        collect(declarations, "", methods, variables)
      end

      parameters = typed = needed = hinted = 0
      @methods.each do |key, shapes|
        # Count each binding position once. A reopening with another shape
        # or an incompatible overload supplies no reliable correspondence.
        # An unknown argument list (?) is not an empty list ().
        functions = methods[key]
        if @forwarding.include?(key) && functions.any? { !_1.is_a?(RBS::Types::Function) }
          functions = [] #: Array[untyped]
        end
        mappings = functions.map { |function| parameter_types(function) }
        slots = slots(key, shapes, mappings)
        parameters += slots.size
        missing&.call(key, nil) unless returns.include?(key) || needing.include?(key)
        unless shapes.size == 1 && !mappings.empty? && mappings.all? { |mapping| mapping.keys.to_set == slots }
          slots.each { |slot| missing&.call(key, slot) } if missing
          next
        end

        slots.each do |slot|
          types = mappings.map { |mapping| mapping.fetch(slot) }
          if !types.all? { concrete?(_1) }
            missing&.call(key, slot)
            hinted += 1 if types.any? { OpenType.hint?(_1) }
          elsif types.any? { InterfaceOnly.in?(_1.to_s) }
            needed += 1
          else
            typed += 1
          end
        end
      end
      results = (@methods.keys.to_set & returns).size
      answered = (@methods.keys.to_set & (needing - returns)).size
      # `void` says that no caller reads the result: neither a class nor untyped.
      nothing = (@methods.keys.to_set & returns).count { |key| void?(methods[key]) }
      hints = @methods.keys.to_set & (hinting - returns - needing)
      if missing
        @variables.each do |owner, name|
          type = variables[[owner, name]]
          missing.call(owner, ["ivar", name.to_s]) unless type && concrete?(type)
        end
      end
      held, open = variables.values_at(*@variables.to_a).compact.partition { concrete?(_1) }
      kept = held.count { InterfaceOnly.in?(_1.to_s) }
      ivars = held.size - kept
      {
        results: ratio(results, @methods.size, answered).merge(void: nothing, hinted: hints.size),
        parameters: ratio(typed, parameters, needed).merge(hinted: hinted),
        ivars: ratio(ivars, @variables.size, kept).merge(hinted: open.size),
        total: ratio(results + typed + ivars, @methods.size + parameters + @variables.size, answered + needed + kept).merge(void: nothing, hinted: hints.size + hinted + open.size)
      }
    rescue RBS::ParsingError => e
      unavailable("invalid generated RBS: #{e.message.lines.first.to_s.strip}")
    end

    private

    # @rbs reason: String
    #: (String) -> Hash[Symbol, untyped]
    def unavailable(reason)
      { results: nil, parameters: nil, ivars: nil, total: nil, reason: reason }
    end

    # The parameters of a method. A delegate has the ones of the method it
    # calls where its signature gives them: `(...)` is what the line spells, and
    # for a reader there is then nothing to type.
    # @rbs key: String
    # @rbs shapes: Set[Set[slot]]
    # @rbs mappings: Array[Hash[slot, untyped]]
    #: (String, Set[Set[slot]], Array[Hash[slot, untyped]]) -> Set[slot]
    def slots(key, shapes, mappings)
      own = (@delegates.include?(key) || @forwarding.include?(key)) && shapes.size == 1 && !mappings.empty? ? mappings.map { _1.keys.to_set } : shapes.to_a
      own.reduce(Set.new) { |all, some| all | some }
    end

    # A slot whose type is only the methods it needs is counted under
    # "interface" and never under "typed", so no sum of the two is made here.
    # @rbs typed: Integer
    # @rbs total: Integer
    # @rbs interface: Integer
    #: (Integer, Integer, ?Integer) -> Hash[Symbol, untyped]
    def ratio(typed, total, interface = 0)
      return { typed: 0, interface: 0, total: 0, percentage: nil, reason: "no slots in scope" } if total.zero?

      { typed: typed, interface: interface, total: total, percentage: (100.0 * typed / total).round(2) }
    end

    # Whether every overload that gives a result gives `void`. Such a result
    # is in "typed" too, as stats counts it.
    # @rbs functions: Array[untyped]
    #: (Array[untyped]) -> bool
    def void?(functions)
      given = functions.map(&:return_type).select { concrete?(_1) }
      given.any? && given.all? { _1.is_a?(RBS::Types::Bases::Void) }
    end

    # @rbs type: untyped
    #: (untyped) -> bool
    def concrete?(type) = !OpenType.untyped?(type)

    # The overloads that a caller may fit. One of a method that takes no block
    # may be there for its body alone, with a block that never returns
    # (Interfaces::ALONE): its untyped parameters hold no caller to anything,
    # and no caller fits it.
    # @rbs key: String
    # @rbs types: Array[untyped]
    #: (String, Array[untyped]) -> Array[untyped]
    def functions(key, types)
      types = types.reject { |type| type.block && type.block.type.return_type.to_s.end_with?("::#{Interfaces::ALONE}") } if @blockless.include?(key)
      types.map(&:type)
    end

    # An overload may ask for a parameter that the def gives a default, so a
    # slot is told by its place or its name, and not by whether a call may
    # leave it out.
    # @rbs parameters: Array[Facts::Parameter]
    #: (Array[Facts::Parameter]) -> Set[slot]
    def parameter_keys(parameters)
      counts = Hash.new(0) #: Hash[String, Integer]
      trailing = false
      keys = Set.new #: Set[slot]
      parameters.each do |param|
        kind = param.kind
        next if %w[block nokey].include?(kind)

        trailing = true if %w[opt rest].include?(kind)
        kind = "post" if trailing && kind == "req"
        if %w[key keyreq].include?(kind)
          keys << ["key", param.name]
        else
          kind = "place" if %w[req opt].include?(kind)
          keys << [kind, counts[kind]]
          counts[kind] += 1
        end
      end
      keys
    end

    # @rbs function: untyped
    #: (untyped) -> Hash[slot, untyped]
    def parameter_types(function)
      types = {} #: Hash[slot, untyped]
      return types unless function.is_a?(RBS::Types::Function)

      { "place" => function.required_positionals + function.optional_positionals, "post" => function.trailing_positionals }.each do |kind, params|
        params.each_with_index { |param, index| types[[kind, index]] = param.type }
      end
      rest = function.rest_positionals
      types[["rest", 0]] = rest.type if rest
      others = function.rest_keywords
      types[["keyrest", 0]] = others.type if others
      function.required_keywords.merge(function.optional_keywords).each { |name, param| types[["key", name.to_s]] = param.type }
      types
    end

    # @rbs declarations: Array[untyped]
    # @rbs owner: String
    # @rbs methods: Hash[String, Array[untyped]]
    # @rbs variables: Hash[[String, Symbol], untyped]
    #: (Array[untyped], String, Hash[String, Array[untyped]], Hash[[String, Symbol], untyped]) -> void
    def collect(declarations, owner, methods, variables)
      declarations.each do |decl|
        case decl
        when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
          name = decl.name.to_s.delete_prefix("::")
          name = "#{owner}::#{name}" unless owner.empty? || decl.name.absolute?
          collect(decl.members, name, methods, variables)
          Stats.declared_methods(decl.members).each do |method, instance, singleton, types|
            methods["#{name}##{method}"].concat(functions("#{name}##{method}", types)) if instance
            methods["#{name}.#{method}"].concat(functions("#{name}.#{method}", types)) if singleton
          end
        when RBS::AST::Members::InstanceVariable
          keep(variables, [owner, decl.name], decl.type)
        when RBS::AST::Members::Attribute
          # `attr_reader name: String` says the type of @name too, and
          # `attr_reader name (): String` that there is no such variable.
          variable = decl.ivar_name.nil? ? :"@#{decl.name}" : decl.ivar_name
          keep(variables, [owner, variable], decl.type) if variable && decl.kind == :instance && !concrete?(variables.fetch([owner, variable], UNKNOWN))
        end
      end
    end

    # A type goes ahead of a hint, whichever of two declarations holds it.
    # @rbs variables: Hash[[String, Symbol], untyped]
    # @rbs key: [String, Symbol]
    # @rbs type: untyped
    #: (Hash[[String, Symbol], untyped], [String, Symbol], untyped) -> void
    def keep(variables, key, type)
      variables[key] = type if concrete?(type) || (OpenType.hint?(type) && !variables.key?(key))
    end
  end
end
