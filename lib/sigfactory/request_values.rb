# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # The arguments that a text reads from the parameters of a request, as
  # `find_presented!(params[:refresh_token])` does. The checker has no type
  # for `params[:refresh_token]`, but Rails builds a request's parameters from
  # a query, a form, a JSON body, and the path, so a value under a key is of
  # one of a few classes (TYPE). The parameter that is handed one takes them.
  # The read itself stays untyped: a controller asks its value for a String's
  # methods all the time, and the type would refuse each such line.
  #
  # Pure: a text in, and for each line and method name the arguments that
  # every call of the name on that line reads so, out; and the texts in, the
  # first places that may put another value into a request out. RequestWrites
  # says which text writes the parameters themselves; this adds what a key of
  # the path is safe from: the query and the body. It knows Prism and nothing
  # of files, Rails, or Steep.
  module RequestValues
    # What a request can hold under a key. An array holds any of them, and a
    # Hash is given as Parameters.
    TYPES = %w[::String ::Integer ::Float bool ::Array[untyped] ::ActionController::Parameters ::ActionDispatch::Http::UploadedFile nil].freeze #: Array[String]
    TYPE = TYPES.join(" | ").freeze #: String

    # The method that the contract on what a request holds is about.
    METHOD = "ActionDispatch::Http::Parameters#parameters" #: String
    # The class of an uploaded file, which an app seldom names.
    UPLOAD = "ActionDispatch::Http::UploadedFile" #: String

    REFUSED = "it is handed a value of a request, and the checker refuses the body for one of the classes such a value can be of" #: String

    # The hashes that the parameters are built from, beside the path.
    SOURCES = %i[query_parameters request_parameters GET POST].to_set.freeze #: Set[Symbol]
    # What a text can spell to change how a request is read.
    WORDS = %w[query_parameters= request_parameters= parameter_parsers parameter_parsers= param_parsers parse_json_times parse_json_times= param_encoding
               action_dispatch.request.query_parameters action_dispatch.request.request_parameters rack.request.form_hash rack.request.form_pairs
               rack.request.query_hash create_additions].to_set.freeze #: Set[String]
    # What makes a text worth a parse.
    HINT = /query_parameters|request_parameters|\bGET\b|\bPOST\b|parameter_parsers|param_parsers|parse_json_times|param_encoding|rack\.request|create_additions/ #: Regexp
    # The calls on one of those hashes that change nothing in it. What the
    # ones after ASKS give may hold a hash of the request, which can be changed.
    ASKS = %i[key? has_key? include? member? value? has_value? present? blank? empty? any? none? keys inspect to_s to_query to_param
              size length count == != eql? hash to_json].to_set.freeze #: Set[Symbol]
    READS = (ASKS + %i[[] fetch dig values values_at slice except merge deep_dup dup clone as_json with_indifferent_access symbolize_keys
                       deep_symbolize_keys transform_values transform_keys select reject filter_map map]).freeze #: Set[Symbol]

    # A value of the parameters: the key it is under, whether it is under a
    # key of what stands there, and the line of the read of `params`, whose
    # receiver the checker must type as Parameters: a mailer's and a channel's
    # `params` hold whatever they were given.
    Value = Data.define(
      :key, #: String
      :inner, #: bool
      :line #: Integer
    )

    # What the calls of one name on one line hand on, by place and by keyword.
    Handed = Data.define(
      :places, #: Hash[Integer, Value]
      :keywords #: Hash[String, Value]
    )
    class Handed
      #: () -> Array[Value]
      def values = places.values + keywords.values
    end

    # Why a value may be of another class: a place for some keys, and one for
    # what is under a key of what stands there.
    Closed = Data.define(
      :keys, #: Hash[String, String]
      :inner #: String?
    )
    class Closed
      # @rbs value: Value
      #: (Value) -> String?
      def reason(value) = keys[value.key] || (inner if value.inner)
    end

    # @rbs text: String
    #: (String) -> Hash[[Integer, String], Handed]
    def self.of(text)
      return {} unless text.match?(/\bparams\b/)

      found = {} #: Hash[[Integer, String], Array[Handed]]
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        (found[[node.location.start_line, node.name.to_s]] ||= []) << handed(node) if node.is_a?(Prism::CallNode)
      end
      alike = found.transform_values do |rows|
        rows.reduce { |one, other| Handed.new(places: one.places.select { |at, value| other.places[at] == value }, keywords: one.keywords.select { |name, value| other.keywords[name] == value }) }
      end
      alike.reject { |_, row| row.places.empty? && row.keywords.empty? }
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Handed
    def self.handed(call)
      list = call.arguments&.arguments || [] #: Array[Prism::Node]
      places = {} #: Hash[Integer, Value]
      list.take_while { !_1.is_a?(Prism::SplatNode) }.each_with_index { |argument, at| (value = value_of(argument)) && places[at] = value }
      keywords = {} #: Hash[String, Value]
      last = list.last
      # A later splat, or a key that the text does not spell, may put another
      # value under the name.
      if last.is_a?(Prism::KeywordHashNode) && last.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
        last.elements.each do |pair|
          next unless pair.is_a?(Prism::AssocNode) && (name = pair.key).is_a?(Prism::SymbolNode)

          # The last value under a name wins.
          value = value_of(pair.value)
          value ? keywords[name.unescaped] = value : keywords.delete(name.unescaped)
        end
      end
      Handed.new(places:, keywords:)
    end

    # The value of the parameters that an expression reads, or nil where it is
    # no such read: `params[:token]`, `params[:repo][:name]`, whose key is
    # repo, and either with `.presence`, which gives the value or nil. What
    # stands under a key and answers `[:name]` is the parameters under it, as
    # a String, an Integer, and an Array raise for a symbol.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Value?
    def self.value_of(node)
      return unless node.is_a?(Prism::CallNode) && node.block.nil? && !node.safe_navigation?

      receiver = node.receiver or return
      return value_of(receiver) if node.name == :presence && node.arguments.nil?
      return unless node.name == :[]

      key = node.arguments&.arguments
      return unless key&.one? && (name = key.first)
      return name.is_a?(Prism::SymbolNode) ? value_of(receiver)&.with(inner: true) : nil unless params?(receiver)

      Value.new(key: name.unescaped, inner: false, line: node.location.start_line) if name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.params?(node)
      node.is_a?(Prism::CallNode) && node.name == :params && node.receiver.nil? && node.arguments.nil? && node.block.nil?
    end

    # The call with the type of what it hands on from the parameters, where
    # the checker has none and the block says that the value stands.
    # @rbs call: Parameters::Call
    # @rbs row: Handed
    # @rbs &stands: (Value) -> boolish
    #: (Parameters::Call, Handed) { (Value) -> boolish } -> Parameters::Call
    def self.typed(call, row, &stands)
      type = ->(held, value) { held == "untyped" && value && stands.call(value) ? TYPE : held } #: ^(String, Value?) -> String
      call.with(
        arguments: call.arguments.each_with_index.map { |(node, held), at| [node, type.call(held, row.places[at])] },
        keywords: call.keywords.to_h { |name, held| [name, type.call(held, row.keywords[name])] }
      )
    end

    # Whether a type holds each class that a value of a request can be of, so
    # it came from one.
    # @rbs type: String?
    #: (String?) -> bool
    def self.holds?(type) = !type.nil? && (TYPES - type.split(" | ")).empty?

    # A key that no text reads.
    NONE = "\0" #: String

    # The keys that a text may write another value under, each with the place.
    # RequestWrites gives one place for all the keys it is asked about, so the
    # block is asked about ever fewer, unless it closes a key that none reads.
    # @rbs keys: Set[String]
    # @rbs &places: (Set[String]) -> Hash[String, String]
    #: (Set[String]) { (Set[String]) -> Hash[String, String] } -> Hash[String, String]
    def self.closed(keys, &places)
      found = places.call(keys)
      return found if keys.size < 2 || found.size < keys.size
      return found unless places.call(Set[NONE]).empty?

      left = [keys] #: Array[Set[String]]
      closed = {} #: Hash[String, String]
      while (some = left.pop)
        found = places.call(some)
        if some.size == 1 || found.size < some.size
          closed.merge!(found)
        else
          left.concat(some.each_slice((some.size + 1) / 2).map(&:to_set))
        end
      end
      closed
    end

    # The first place that may put another value into the query or the body of
    # a request, or read them another way, and the first that may change what
    # is under a key of them.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> [String?, String?]
    def self.opened(texts)
      inner = nil #: String?
      texts.sort.each do |path, text|
        next unless text.match?(HINT)

        quiet = Set.new #: Set[Prism::Node]
        quiet.compare_by_identity
        late = Set.new #: Set[Prism::Node]
        late.compare_by_identity
        nodes = [[Prism.parse(text).value, false, false]] #: Array[[Prism::Node, bool, bool]]
        nodes.each do |node, controls, stubs|
          controls = controller?(node) if node.is_a?(Prism::ClassNode)
          controls = false if node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode) || (node.is_a?(Prism::DefNode) && (node.receiver || RUNS.include?(node.name)))
          stubs = RequestWrites::STUBBED.include?(node.name) if node.is_a?(Prism::CallNode)
          nodes.concat(node.compact_child_nodes.map { [_1, controls, stubs] })
          # The key of a pair names a value that is handed on.
          quiet << node.key if node.is_a?(Prism::AssocNode) && !stubs
          if node.is_a?(Prism::CallNode)
            receiver = node.receiver
            if receiver && READS.include?(node.name) && node.block.nil?
              quiet << receiver
              # A copy of both joined leaves each as it is.
              node.arguments&.arguments&.each { quiet << _1 } if node.name == :merge && SOURCES.include?(name_of(receiver))
              inner ||= "#{path}:#{node.location.start_line}" if SOURCES.include?(name_of(receiver)) && !ASKS.include?(node.name)
            end
            late << node if controls && SOURCES.include?(node.name) && node.arguments.nil? && name_of(receiver) == :request && receiver.is_a?(Prism::CallNode) && receiver.receiver.nil?
          end
          next unless opens?(node, quiet)

          place = "#{path}:#{node.location.start_line}"
          return [place, place] unless late.include?(node)

          inner ||= place
        end
      end
      [nil, inner]
    end

    # The methods of a controller that run before Rails has joined the query,
    # the body, and the path, which its instrumentation does ahead of every
    # callback. What a later line does to the query itself changes no key of
    # the parameters.
    RUNS = %i[initialize dispatch process process_action set_request! run_callbacks].to_set.freeze #: Set[Symbol]

    # @rbs node: Prism::ClassNode
    #: (Prism::ClassNode) -> bool
    def self.controller?(node)
      above = node.superclass
      node.constant_path.slice.end_with?("Controller") && !above.nil? && above.slice.match?(/Controller\z|\AActionController::(?:Base|API)\z/)
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Symbol?
    def self.name_of(node) = node.is_a?(Prism::CallNode) ? node.name : nil

    # @rbs node: Prism::Node
    # @rbs quiet: Set[Prism::Node]
    #: (Prism::Node, Set[Prism::Node]) -> bool
    def self.opens?(node, quiet)
      case node
      when Prism::CallNode then WORDS.include?(node.name.to_s) || (SOURCES.include?(node.name) && !quiet.include?(node))
      when Prism::DefNode then WORDS.include?(node.name.to_s) || SOURCES.include?(node.name)
      when Prism::SymbolNode, Prism::StringNode then !quiet.include?(node) && (WORDS.include?(node.unescaped) || %w[query_parameters request_parameters].include?(node.unescaped))
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode, Prism::CallTargetNode
        WORDS.include?((node.is_a?(Prism::CallTargetNode) ? node.name : node.write_name).to_s)
      else false
      end
    end
  end
end
