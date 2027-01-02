# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "checker/templates"
require_relative "doubts/partial_places"
require_relative "results"
require_relative "trees"

module Sigfactory
  # The types of the locals that the renders pass to a partial with no strict
  # locals. Action View makes such a partial a method for each set of names
  # that a render hands it, so a local holds what one of these renders
  # passed, and a render that leaves the name out gives the partial no such
  # local at all.
  #
  # It is pure: the templates, the places that may render each, and the types
  # that the checker gave the arguments there in, the type of each local out,
  # or why there is none. It lists the forms of a render it reads, and a place
  # in any other form leaves every local of the partial untyped. It knows
  # Prism and nothing of the checker, files, or the booted app.
  class PartialLocals
    # What `sigfactory assumed` says of these types.
    PREMISE = "no gem renders a partial of the app by its path with other locals than the app's own renders pass; one that renders a record alone is counted" #: String
    # The calls that hand their options to a partial as Action View's render
    # does.
    RENDERS = %i[render render_to_string partial!].to_set.freeze #: Set[Symbol]
    # The relations whose elements are records of the class in front.
    COLLECTION = /::ActiveRecord_(?:Relation|AssociationRelation|Associations_CollectionProxy)\z/ #: Regexp
    # A class, or an object of one with an interface beside it. A value that
    # may be nil is left out: the template may have tested it in a way that
    # the checker does not follow, and no finding may stand on that.
    PLAIN = /\A(?:::[A-Z]\w*(?:::[A-Z]\w*)*|\(?::[A-Z]\w*(?:::\w+)* & ::[A-Z]\w*(?:::\w+)*\)?|bool|true|false)\z/ #: Regexp
    # A text that may give a record the partial of another name than its
    # class's.
    PATHS = /\bto_partial_path\b|(?:\bdef\s+(?:self\.)?|[:"'])model_name\b/ #: Regexp
    # The locals that Action View makes itself beside one for an element.
    COUNTED = /_(?:counter|iteration)\z/ #: Regexp

    # @rbs @models: Set[String]
    # @rbs @renders: Hash[String, Hash[Integer, [Prism::CallNode, Hash[String, Prism::Node], String?]]]
    # @rbs @texts: Hash[String, String]
    # @rbs @away: PartialPlaces
    # @rbs @unread: Set[String] -- the paths of the texts of away
    # @rbs @by_class: bool
    # @rbs @options_named: bool?

    # texts holds the Ruby of each file and template by its own path, and
    # models the names of the classes whose objects are records. away holds
    # the Ruby that the checker does not read: a render there passes what
    # nobody typed.
    # @rbs texts: Hash[String, String]
    # @rbs models: Set[String]
    # @rbs away: Hash[String, String]
    #: (Hash[String, String], Set[String], ?away: Hash[String, String]) -> void
    def initialize(texts, models, away: {})
      @texts = texts
      @models = models
      @renders = {}
      @by_class = [texts, away].none? { |each| each.each_value.any? { _1.scrub.match?(PATHS) } }
      @unread = away.keys.to_set
      @away = PartialPlaces.new(away) { true }
    end

    # Each local of the templates with its type. The calls are the ones the
    # checker found, by the path of the template itself.
    # @rbs templates: Array[Facts::Template]
    # @rbs calls: Array[Parameters::Call]
    # @rbs &places: (Facts::Template) -> Array[PartialPlaces::Place] -- every place that may render the template
    #: (Array[Facts::Template], Array[Parameters::Call]) { (Facts::Template) -> Array[PartialPlaces::Place] } -> Array[Parameters::Decision]
    def rows(templates, calls, &places)
      found = {} #: Hash[[String, Integer], Array[Parameters::Call]]
      calls.each { (found[[_1.path, _1.line]] ||= []) << _1 if RENDERS.include?(_1.name.to_sym) }
      # A template whose Ruby nobody read may render any partial.
      return [] unless templates.all? { _1.code || @unread.include?(_1.path) }

      templates.sort_by(&:path).flat_map do |template|
        names = (template.undeclared_locals || []) - PartialLocals.kept(template)
        next [] if names.empty? || template.locals

        at = places.call(template) + @away.named(PartialPlaces.name(template.path)) + @away.open
        names.map do |name|
          type, reason = decide(template, name, at, found)
          Parameters::Decision.new(owner: template.path, method: Templates::METHOD, parameter: name, type:, reason:)
        end
      end
    end

    # The types of the locals of each template, by its path, out of the
    # decisions about all parameters: no method has a path for its owner.
    # @rbs rows: Array[Parameters::Decision]
    #: (Array[Parameters::Decision]) -> Hash[String, Hash[String, String]]
    def self.types(rows)
      found = {} #: Hash[String, Hash[String, String]]
      rows.each do |row|
        next if row.owner.start_with?("::") || row.type.nil?

        (found[row.owner] ||= {})[row.parameter] = row.type
      end
      found
    end

    # The names of the template that a note can say no type of: one that it
    # writes itself, or that a binding may.
    # @rbs template: Facts::Template
    #: (Facts::Template) -> Array[String]
    def self.kept(template)
      names = template.undeclared_locals || []
      nodes = Templates.nodes(Trees.parse(template.code.to_s).value)
      return names if nodes.any? { |node| node.is_a?(Prism::CallNode) && %i[binding eval instance_eval instance_exec].include?(node.name) }

      written = nodes.filter_map do |node|
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
          Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::BlockLocalVariableNode then node.name.to_s
        end
      end
      names & written
    end

    # Whether a text writes `partial` as data that may reach a render: a key
    # of a hash with no literal behind it, a symbol, or a string.
    # @rbs text: String
    #: (String) -> bool
    def self.names_partials?(text)
      return false unless text.scrub.include?("partial")

      nodes = Templates.nodes(Trees.parse(text).value)
      plain = nodes.flat_map do |node|
        case node
        when Prism::CallNode
          next [] unless RENDERS.include?(node.name)

          (node.arguments&.arguments || []).grep(Prism::KeywordHashNode).flat_map(&:compact_child_nodes).filter_map { _1.key if _1.is_a?(Prism::AssocNode) }
        when Prism::AssocNode then PartialPlaces.literal(node.value) ? [node.key] : []
        else []
        end
      end
      nodes.any? { |node| (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped.scrub == "partial" && plain.none? { _1.equal?(node) } }
    end

    private

    # @rbs template: Facts::Template
    # @rbs name: String
    # @rbs places: Array[PartialPlaces::Place]
    # @rbs calls: Hash[[String, Integer], Array[Parameters::Call]]
    #: (Facts::Template, String, Array[PartialPlaces::Place], Hash[[String, Integer], Array[Parameters::Call]]) -> [String?, String?]
    def decide(template, name, places, calls)
      left = "so sigfactory leaves it untyped"
      return [nil, "Action View counts it itself, #{left}"] if name.match?(COUNTED)

      # A library that is given a record alone, as `turbo_stream.replace(order)`,
      # renders the partial that the class of the record names.
      types = name == PartialPlaces.name(template.path) ? named_by(name) : [] #: Array[String]
      return [nil, "no render of the app passes it, #{left}"] if places.empty?

      places.each do |place|
        given, reason = passed(template, name, place, calls)
        return [nil, "#{reason}, #{left}"] if reason

        types.concat(given)
      end
      return [nil, "no render of the app passes it, #{left}"] if types.empty?

      Results.typed(Results.union(types.uniq), "its type", ", #{left}")
    end

    # Whether some text names a partial by a value, or writes the word in
    # another way, outside the options written at a render.
    #: () -> bool
    def options_named?
      known = @options_named
      return known unless known.nil?

      @options_named = @texts.each_value.any? { PartialLocals.names_partials?(_1) }
    end

    # The models whose records a partial of that name is for.
    # @rbs name: String
    #: (String) -> Array[String]
    def named_by(name)
      @models.select { |model| model.split("::").last.to_s.gsub(/([a-z\d])([A-Z])|([A-Z])(?=[A-Z][a-z])/) { "#{$1 || $3}_#{$2}" }.downcase == name }.map { "::#{_1}" }.sort
    end

    # The types that the render at the place passes for the name, none where
    # it leaves the name out, or why that is not known.
    # @rbs template: Facts::Template
    # @rbs name: String
    # @rbs place: PartialPlaces::Place
    # @rbs calls: Hash[[String, Integer], Array[Parameters::Call]]
    #: (Facts::Template, String, PartialPlaces::Place, Hash[[String, Integer], Array[Parameters::Call]]) -> [Array[String], String?]
    def passed(template, name, place, calls)
      given = place.given
      call, options, form = given && renders(place.path).fetch(given.location.start_offset, nil)
      return [[], "#{place.path} may render the partial in a way that does not show what it passes"] unless given && call && options && form
      # A value in the place of the path may be a hash of options that names
      # this partial and passes it locals.
      return [[], "a hash of options in the app's code names a partial by a value"] if form == "value" && PartialPlaces.literal(given).nil? && options_named?

      at = "#{place.path}:#{call.location.start_line}"
      own = PartialPlaces.name(template.path)
      each = element(call, given, options, form, own)
      return [[], "#{at} names the local of each record by a value"] if each.nil?

      if each.first == name
        found = typed(place.path, call, each.last, calls)
        types = found.map { |type| element_type(type, each.last) }
      elsif options.key?("locals") && (form != "value" || call.name == :partial!)
        return [[], "#{at} passes its locals in a hash"]
      elsif options.key?(name) && form == "value"
        types = typed(place.path, call, name, calls)
      else
        return [[], nil]
      end
      return [[], "the checker gives no type to what #{at} passes for it"] if types.empty? || types.any?(&:nil?)

      # Action View finds the partial by the name of the record's own class, so
      # the record it passes here is of a class of that name (named_by).
      return [[], nil] if @by_class && each.first == name && PartialPlaces.literal(given).nil? && name == own

      arms = types.flat_map { Results.arms(_1.to_s) }.uniq
      odd = arms.find { !_1.match?(PLAIN) }
      return [[], "#{at} passes a value of #{odd == "nil" ? "a type with nil" : "the type #{odd}"} for it"] if odd

      [arms, nil]
    end

    # The local that takes the record or each element, and the key that gives
    # it: an empty pair where the render passes none, nil where the text does
    # not show its name. Beside a name alone, Action View takes every option
    # for a local, and Jbuilder does not.
    # @rbs call: Prism::CallNode
    # @rbs given: Prism::Node
    # @rbs options: Hash[String, Prism::Node]
    # @rbs form: String
    # @rbs own: String
    #: (Prism::CallNode, Prism::Node, Hash[String, Prism::Node], String, String) -> [String, Symbol | String]?
    def element(call, given, options, form, own)
      literal = PartialPlaces.literal(given)
      key = if literal.nil? then form == "value" ? :first : "partial"
            elsif form == "value" && !call.name.end_with?("!") then nil
            elsif options.key?("collection") then "collection"
            elsif options.key?("object") then "object"
            end
      return ["", ""] unless key

      named = options.key?("as") ? PartialPlaces.literal(options.fetch("as")) : own
      named && [named, key]
    end

    # What the checker said of an argument of the renders on that line. Two
    # of them cannot be told apart, and then each counts.
    # @rbs path: String
    # @rbs call: Prism::CallNode
    # @rbs key: Symbol | String
    # @rbs calls: Hash[[String, Integer], Array[Parameters::Call]]
    #: (String, Prism::CallNode, Symbol | String, Hash[[String, Integer], Array[Parameters::Call]]) -> Array[String?]
    def typed(path, call, key, calls)
      found = calls.fetch([path, call.location.start_line], []).select { _1.name == call.name.to_s }
      on_line = renders(path).each_value.map(&:first).uniq(&:object_id).count { _1.name == call.name && _1.location.start_line == call.location.start_line }
      return [nil] if found.size != on_line || found.any?(&:spread)

      found.filter_map do |one|
        if key == :first then one.arguments.first&.last || "untyped"
        else one.keywords.fetch(key.to_s, nil)
        end
      end
    end

    # The type of a record that the value holds, or of the value itself.
    # @rbs type: String?
    # @rbs key: Symbol | String
    #: (String?, Symbol | String) -> String?
    def element_type(type, key)
      return unless type
      return type if key == "object"

      found = Results.arms(type).map do |arm|
        model = arm.sub(COLLECTION, "")
        return unless @models.include?(model.delete_prefix("::")) && (arm != model || key != "collection")

        model
      end
      Results.union(found.uniq)
    end

    # Each render of a text by where the value starts that says what it
    # renders, with its options, and "value" where that value is its first
    # argument, so that the options are the locals.
    # @rbs path: String
    #: (String) -> Hash[Integer, [Prism::CallNode, Hash[String, Prism::Node], String?]]
    def renders(path)
      @renders[path] ||= begin
        found = {} #: Hash[Integer, [Prism::CallNode, Hash[String, Prism::Node], String?]]
        Templates.nodes(Trees.parse(@texts.fetch(path, "")).value).each do |node|
          next unless node.is_a?(Prism::CallNode) && RENDERS.include?(node.name)

          given = node.arguments&.arguments || []
          options = keys(given) or next
          values = given.reject { _1.is_a?(Prism::KeywordHashNode) }
          next if values.size > 1

          named = values.first || options["partial"] || options["layout"] || options["collection"] or next
          found[named.location.start_offset] = [node, options, values.empty? ? "options" : "value"]
        end
        found
      end
    end

    # The options by their names, nil where one has no name in the text.
    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Hash[String, Prism::Node]?
    def keys(given)
      pairs = given.grep(Prism::KeywordHashNode).flat_map(&:compact_child_nodes)
      pairs.to_h do |pair|
        return unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode)

        [key.unescaped.to_s, pair.value] #: [String, Prism::Node]
      end
    end
  end
end
