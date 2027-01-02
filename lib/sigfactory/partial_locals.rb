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
    # The options that say which partial a render takes.
    NAMING = (PartialPlaces::NAMES + ["collection"]).freeze #: Set[String]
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
    # class's, or a partial of its name to another object: Action Text hands
    # the partial of an attachable the attachment around the record.
    PATHS = /\bto_partial_path\b|(?:\bdef\s+(?:self\.)?|[:"'])model_name\b|\bAttachable\b|attachable_partial_path\b|^[^#\n]*\bacronym\b/ #: Regexp
    # The locals that Action View or Jbuilder makes itself beside one for an
    # element.
    COUNTED = /_(?:counter|iteration)\z|\Ajson\z/ #: Regexp
    # The folders of partials that a library renders with objects of its own.
    LIBRARIES = %r{\Aapp/views/(?:action_text|active_storage|layouts)/} #: Regexp
    # The methods on the way from a render to its partial. Another body of one
    # may add a local that no render shows.
    ON_THE_WAY = %w[
      render render_to_string render_to_body render_to_response partial! view_renderer in_rendering_context
      _render_template _normalize_render _normalize_args _normalize_options _process_options _process_render_template_options _render_to_body_with_renderer
      render_partial render_partial_to_object render_to_object render_partial_template render_object_with_partial render_object_derive_partial
      render_collection_with_partial render_collection_derive_partial render_collection find_template
      _render_partial _render_partial_with_options _render_explicit_partial _render_active_model_partial
    ].freeze #: Array[String]
    # The calls whose block runs on an object of another kind, or hands it on:
    # `with_options(order: one)` adds its options to each call in the block.
    TURNS = %i[with_options instance_eval instance_exec class_eval class_exec module_eval module_exec].to_set.freeze #: Set[Symbol]
    # The words that a text may hand to what defines or calls by a name, and
    # the key that hands locals on. PartialPlaces asks for `render` itself.
    SPELLED = (ON_THE_WAY - ["render"] + %w[locals with_options]).to_set.freeze #: Set[String]
    # Code in a string that writes such a body.
    WRITTEN = /\bdef\s+(?:self\.)?(?:#{Regexp.union(ON_THE_WAY)})(?![\w?=])/ #: Regexp
    MAY_HIDE = /\bbroadcast|(?<!\w)(?:#{Regexp.union((SPELLED + %w[render]).to_a)})(?![\w?=])/ #: Regexp
    # The receivers of a render that hand on what they are given.
    PLAIN_RECEIVERS = %w[json helpers view_context controller self].to_set.freeze #: Set[String]
    # The options by which a library that renders a record's own partial
    # passes it another object.
    HANDED = %w[object as collection].to_set.freeze #: Set[String]

    # A name that starts with an underscore, as the file of a partial does.
    OWN_FILE = /(?<![\w@$])_[[:alnum:]]|\\[ux0-7]/ #: Regexp

    # @rbs @models: Set[String]
    # @rbs @every_text: Hash[String, String] -- the texts that the checker does not read among them
    # @rbs @own_files: Hash[String, String]?
    # @rbs @renders: Hash[String, Hash[Integer, [Prism::CallNode, Hash[String, Prism::Node], String?]]]
    # @rbs @texts: Hash[String, String]
    # @rbs @away: PartialPlaces
    # @rbs @unread: Set[String] -- the paths of the texts of away
    # @rbs @by_class: bool
    # @rbs @options_named: bool?
    # @rbs @replaced: bool
    # @rbs @hidden: String? -- why no render shows all it passes

    # texts holds the Ruby of each file and template by its own path, and
    # models the names of the classes whose objects are records. away holds
    # the Ruby that the checker does not read: a render there passes what
    # nobody typed. replaced is the place of a definition that may put another
    # body in the place of one ON_THE_WAY.
    # @rbs texts: Hash[String, String]
    # @rbs models: Set[String]
    # @rbs away: Hash[String, String]
    # @rbs replaced: String?
    #: (Hash[String, String], Set[String], ?away: Hash[String, String], ?replaced: String?) -> void
    def initialize(texts, models, away: {}, replaced: nil)
      @texts = texts
      @models = models
      @renders = {}
      @by_class = [texts, away].none? { |each| each.each_value.any? { _1.scrub.match?(PATHS) } }
      @hidden = replaced ? "#{replaced} may change what a render passes" : PartialLocals.hidden(texts.merge(away))
      @unread = away.keys.to_set
      @away = PartialPlaces.new(away) { true }
      @every_text = texts.merge(away)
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

      # A partial's own name for a local reads as a call, since its text writes
      # no such local. So any other node of the name is one that the text
      # gives a value: a write, a pattern, or a parameter of any kind.
      written = nodes.filter_map do |node|
        node.public_send(:name).to_s if !node.is_a?(Prism::CallNode) && node.respond_to?(:name)
      end
      # In a block, these stand for its parameter.
      written += %w[it _1 _2 _3 _4 _5 _6 _7 _8 _9]
      names & written
    end

    # Whether a text writes `partial`, or another option that names one, as
    # data that may reach a render: a key
    # of a hash with no literal behind it, a symbol, or a string.
    # @rbs text: String
    #: (String) -> bool
    def self.names_partials?(text)
      return false unless NAMING.any? { text.scrub.include?(_1) }

      nodes = Templates.nodes(Trees.parse(text).value)
      plain = nodes.flat_map do |node|
        case node
        when Prism::CallNode
          next [] unless RENDERS.include?(node.name)

          (node.arguments&.arguments || []).grep(Prism::KeywordHashNode).flat_map(&:compact_child_nodes).filter_map { _1.key if _1.is_a?(Prism::AssocNode) }
        when Prism::AssocNode then PartialPlaces.literal(node.value)&.match?(%r{\A\z|/}) ? [node.key] : []
        else []
        end
      end
      nodes.any? { |node| (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && NAMING.include?(node.unescaped.scrub) && plain.none? { _1.equal?(node) } }
    end

    # Why a render of the texts may pass a partial what its own text does not
    # show, or nil: each such place may reach any partial of the app.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.hidden(texts)
      merging = texts.each_value.any? { _1.scrub.match?(/\bwith_options\b|\bOptionMerger\b/) }
      texts.sort.each do |path, text|
        next unless text.scrub.match?(MAY_HIDE) || (merging && text.scrub.match?(/\brender|\bpartial!/))

        line = hiding_line(Trees.parse(text).value, merging) or next
        return "#{path}:#{line} may pass a partial what no render shows"
      end
      nil
    end

    # The line of the first such place at or below the node.
    # @rbs tree: Prism::Node
    # @rbs merging: bool -- whether some text adds options to the calls on an object
    #: (Prism::Node, bool) -> Integer?
    def self.hiding_line(tree, merging)
      told = Set.new.compare_by_identity #: Set[Prism::Node?]
      waiting = [[tree, false]] #: Array[[Prism::Node, bool]]
      while (node, turned = waiting.pop)
        case node
        when Prism::CallNode
          return node.location.start_line if adds?(node, merging, turned)

          turned ||= merging && TURNS.include?(node.name)
          hashes = (node.arguments&.arguments || []).select { _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::HashNode) }
          hashes.each { |hash| told << key(hash, "locals") if RENDERS.include?(node.name) || !partial_of(hash).to_s.empty? }
        when Prism::HashNode
          # A path names its partial, which then stays untyped.
          told << key(node, "locals") if partial_of(node).to_s.include?("/")
        when Prism::SymbolNode, Prism::StringNode
          word = node.unescaped.scrub
          return node.location.start_line if SPELLED.include?(word) && !told.include?(node)
          return node.location.start_line if word.include?("def ") && word.match?(WRITTEN)
        end
        node.compact_child_nodes.each { waiting << [_1, turned] }
      end
    end

    # Whether the call may add to what a render passes, or be a render that
    # something else adds to.
    # @rbs call: Prism::CallNode
    # @rbs merging: bool
    # @rbs turned: bool
    #: (Prism::CallNode, bool, bool) -> bool
    def self.adds?(call, merging, turned)
      return call.block.is_a?(Prism::BlockArgumentNode) if call.name == :with_options

      if RENDERS.include?(call.name)
        from = call.receiver&.slice
        return turned || (merging && !from.nil? && !PLAIN_RECEIVERS.include?(from) && !from.match?(/\A[A-Z][\w:]*(?:\.renderer)?\z/))
      end
      return false unless call.name.start_with?("broadcast")

      # Turbo renders the record's own partial where the call names none.
      pairs = (call.arguments&.arguments || []).grep(Prism::KeywordHashNode).flat_map(&:compact_child_nodes)
      return true unless pairs.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }

      hash = (call.arguments&.arguments || []).grep(Prism::KeywordHashNode).first
      !hash.nil? && partial_of(hash).to_s.empty? && HANDED.any? { key(hash, _1) }
    end

    # The key of that name in a hash.
    # @rbs hash: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> Prism::Node?
    def self.key(hash, name)
      hash.compact_child_nodes.filter_map { _1.key if _1.is_a?(Prism::AssocNode) }.find { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && _1.unescaped == name }
    end

    # What a hash writes out for `partial:`, nil where it does not.
    # @rbs hash: Prism::Node
    #: (Prism::Node) -> String?
    def self.partial_of(hash)
      named = key(hash, "partial") or return
      pair = hash.compact_child_nodes.find { _1.is_a?(Prism::AssocNode) && _1.key.equal?(named) }
      PartialPlaces.literal(pair.value) if pair.is_a?(Prism::AssocNode)
    end

    private

    # The places that spell the name of a partial with its underscore, by the
    # bare name. No view renders a partial so, but a controller finds the file
    # by that name as it finds a page: `render "orders/_row", locals: { order: 1 }`.
    #: () -> Hash[String, String]
    def own_files
      @own_files ||= begin
        found = {} #: Hash[String, String]
        @every_text.sort.each do |path, text|
          next unless text.scrub.match?(OWN_FILE)

          Templates.nodes(Trees.parse(text).value).each do |node|
            # An action of that name renders it with no name written.
            spelled = case node
                      when Prism::StringNode, Prism::SymbolNode then node.unescaped.scrub
                      when Prism::DefNode then node.name.to_s
                      end
            last = spelled&.split("/")&.last or next
            found[PartialPlaces.name(last)] ||= "#{path}:#{node.location.start_line}" if last.start_with?("_")
          end
        end
        found
      end
    end

    # @rbs template: Facts::Template
    # @rbs name: String
    # @rbs places: Array[PartialPlaces::Place]
    # @rbs calls: Hash[[String, Integer], Array[Parameters::Call]]
    #: (Facts::Template, String, Array[PartialPlaces::Place], Hash[[String, Integer], Array[Parameters::Call]]) -> [String?, String?]
    def decide(template, name, places, calls)
      left = "so sigfactory leaves it untyped"
      return [nil, "Action View counts it itself, #{left}"] if name.match?(COUNTED)
      return [nil, "#{@hidden}, #{left}"] if @hidden
      if (spelled = own_files[PartialPlaces.name(template.path)])
        return [nil, "#{spelled} spells the file of the partial, which a controller may render as a page, #{left}"]
      end
      return [nil, "a library renders the partial with objects of its own, #{left}"] if template.path.match?(LIBRARIES)
      return [nil, "a record may have a partial of another name than its class's, #{left}"] if !@by_class && name == PartialPlaces.name(template.path)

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
      @models.select { |model| model.split("::").last.to_s.gsub(/(?<=[A-Z])(?=[A-Z][a-z])|(?<=[a-z\d])(?=[A-Z])/, "_").downcase == name }.map { "::#{_1}" }.sort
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
      # A splat may hold the path and a hash of locals beside it.
      given = nil if given.is_a?(Prism::SplatNode) || given.is_a?(Prism::ForwardingArgumentsNode)
      call, options, form = given && renders(place.path).fetch(given.location.start_offset, nil)
      return [[], "#{place.path} may render the partial in a way that does not show what it passes"] unless given && call && options && form
      # A value in the place of the path may be a hash of options that names
      # this partial and passes it locals.
      return [[], "a hash of options in the app's code names a partial by a value"] if form == "value" && PartialPlaces.literal(given).nil? && options_named?

      at = "#{place.path}:#{call.location.start_line}"
      own = PartialPlaces.name(template.path)
      each = element(call, given, options, form, own)
      return [[], "#{at} names the local of each record by a value"] if each.nil?

      bang = call.name == :partial!
      if each.first == name
        found = typed(place.path, call, each.last, calls)
        types = found.map { |type| element_type(type, each.last) }
      # A controller takes the locals beside a path in a value, and a view
      # passes them on as one local.
      elsif options.key?("locals") && (form != "value" || bang || PartialPlaces.literal(given).nil?)
        return [[], "#{at} passes its locals in a hash"]
      elsif options.key?(name) && (form == "value" || bang)
        types = typed(place.path, call, name, calls)
      else
        return [[], nil]
      end
      return [[], "the checker gives no type to what #{at} passes for it"] if types.empty? || types.any?(&:nil?)

      # Action View finds the partial by the name of the record's own class, so
      # the record it passes here is of a class of that name (named_by).
      return [[], nil] if each.first == name && PartialPlaces.literal(given).nil? && name == own && named_by(name).any?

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
            elsif form == "value" && call.name != :partial! then nil
            elsif options.key?("collection") then "collection"
            elsif form == "value" then nil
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
