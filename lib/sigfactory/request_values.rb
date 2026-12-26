# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "new_lines"
require_relative "trees"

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
    HINT = /query_parameters|request_parameters|\bGET\b|\bPOST\b|parameter_parsers|param_parsers|parse_json_times|param_encoding|rack\.request|create_additions|presence/ #: Regexp
    # The calls on one of those hashes that change nothing in it. What some of
    # them give may be a hash under a key, which stays a hash whatever is done
    # to it.
    READS = %i[key? has_key? include? member? value? has_value? present? blank? empty? any? none? keys inspect to_s to_query to_param
              size length count == != eql? hash to_json [] fetch dig values values_at slice except merge deep_dup dup clone as_json with_indifferent_access symbolize_keys
                       deep_symbolize_keys transform_values transform_keys select reject filter_map map].to_set.freeze #: Set[Symbol]

    # A value of the parameters: the key it is under, and the line of the read
    # of `params`, whose receiver the checker must type as Parameters: a
    # mailer's and a channel's `params` hold whatever they were given.
    Value = Data.define(
      :key, #: String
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

    # @rbs text: String
    #: (String) -> Hash[[Integer, String], Handed]
    def self.of(text)
      return {} unless text.match?(/\bparams\b/)

      found = {} #: Hash[[Integer, String], Array[Handed]]
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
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
    # no such read: `params[:token]`, and that with `.presence`, which gives
    # the value or nil. `params[:repo][:name]` is none: what stands under repo
    # is an object that any code which holds it may write.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Value?
    def self.value_of(node)
      return unless node.is_a?(Prism::CallNode) && node.block.nil? && !node.safe_navigation?

      receiver = node.receiver or return
      return value_of(receiver) if node.name == :presence && node.arguments.nil?
      key = node.arguments&.arguments
      return unless node.name == :[] && params?(receiver) && key&.one? && (name = key.first)

      Value.new(key: name.unescaped, line: node.location.start_line) if name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)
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

    # The parameters with the type of a request's value that the body passes
    # to a call that the checker refuses. Workspace#fitting_requests finds the other
    # refusals after the rounds, but the result of such a call is untyped, and
    # so is all that the rounds make of it.
    # @rbs calls: Array[Parameters::Call]
    # @rbs parameters: Array[Parameters::Decision]
    # @rbs texts: Hash[String, String]
    #: (Array[Parameters::Call], Array[Parameters::Decision], Hash[String, String]) -> Array[[String, String, String]]
    def self.refused(calls, parameters, texts)
      held = parameters.select { holds?(_1.type) }
      return [] if held.empty?

      calls.select { _1.kind == "error" }.group_by(&:path).flat_map do |path, rows|
        scopes = NewLines.scopes(texts.fetch(path, ""))
        rows.flat_map do |call|
          # A checker writes a union it passes in parentheses.
          passed = (call.arguments.map(&:last) + call.keywords.values).map { _1.delete_prefix("(").delete_suffix(")") }
          inside = scopes.select { _1.lines.cover?(call.line) }.min_by { _1.lines.count }&.name
          held.select { |row| passed.include?(row.type) && row.method.delete_prefix("self.") == inside }.map { [_1.owner, _1.method, _1.parameter] }
        end
      end
    end

    # The first place that may put another value into the query or the body of
    # a request, or read them another way.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.opened(texts)
      # The app that shows an exception runs a second action on the request.
      again = texts.any? { |_, text| text.include?("exceptions_app") }
      texts.sort.each do |path, text|
        next unless text.match?(HINT)

        quiet = Set.new #: Set[Prism::Node]
        quiet.compare_by_identity
        late = Set.new #: Set[Prism::Node]
        late.compare_by_identity
        nodes = [[Trees.parse(text).value, false, false]] #: Array[[Prism::Node, bool, bool]]
        nodes.each do |node, controls, stubs|
          controls = controller?(node) if node.is_a?(Prism::ClassNode)
          controls = false if node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode) || (node.is_a?(Prism::DefNode) && (node.receiver || RUNS.include?(node.name)))
          stubs = RequestWrites::STUBBED.include?(node.name) if node.is_a?(Prism::CallNode)
          nodes.concat(node.compact_child_nodes.map { [_1, controls, stubs] })
          # The key of a pair names a value that is handed on.
          quiet << node.key if node.is_a?(Prism::AssocNode) && !stubs
          quiet.merge(verbs(node))
          if node.is_a?(Prism::CallNode)
            receiver = node.receiver
            if receiver && READS.include?(node.name) && node.block.nil?
              quiet << receiver
              # A copy of both joined leaves each as it is.
              node.arguments&.arguments&.each { quiet << _1 } if node.name == :merge && SOURCES.include?(name_of(receiver))
            end
            late << node if controls && SOURCES.include?(node.name) && node.arguments.nil? && name_of(receiver) == :request && receiver.is_a?(Prism::CallNode) && receiver.receiver.nil?
          end
          next unless opens?(node, quiet)

          return "#{path}:#{node.location.start_line}" if again || !late.include?(node)
        end
      end
      nil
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

    # What a word may name for a send, a method object, or a macro: a hash
    # that the parameters are built from, or the call that a read of a value
    # may end with, which another class may answer.
    NAMED = %w[query_parameters request_parameters GET POST presence].to_set.freeze #: Set[String]
    # The calls that ask whether a word is in a list, compare it, or take it
    # out of one.
    COMPARED = %i[include? member? exclude? in? - & == != === eql? casecmp casecmp? start_with? end_with?].to_set.freeze #: Set[Symbol]

    # The words GET and POST that name the method of a request and no method
    # of an object: under a key (`via: %i[GET]`), in a comparison, and in a
    # case.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.verbs(node)
      held =
        case node
        when Prism::AssocNode then [node.value]
        when Prism::WhenNode then node.conditions
        when Prism::OptionalKeywordParameterNode, Prism::OptionalParameterNode then node.name.end_with?("method", "verb") ? [node.value] : []
        when Prism::CallNode then COMPARED.include?(node.name) ? [node.receiver, *node.arguments&.arguments] : []
        else []
        end #: Array[Prism::Node?]
      held.flat_map { _1.is_a?(Prism::ArrayNode) ? _1.elements : [_1] }.select { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && %w[GET POST].include?(_1.unescaped) }.compact
    end

    # What draws a route, beside a file of config/routes.
    DRAWING = /\broutes\s*\.\s*(?:draw|append|prepend)\b|\.draw\b/ #: Regexp

    # The calls that take the options of a route.
    DRAWS = %i[get post put patch delete options connect match root scope defaults with_options resources resource namespace controller].to_set.freeze #: Set[Symbol]

    # The keys that a route may give a value of a class that no request holds,
    # as `get "all", to: "crates#show", size: :big` does, each with the place.
    # The booted app shows the routes of its own environment, so this asks the
    # text, where another one may be drawn. An option that the text does not
    # spell counts for every key.
    # @rbs texts: Hash[String, String]
    # @rbs keys: Set[String]
    #: (Hash[String, String], Set[String]) -> Hash[String, String]
    def self.routed(texts, keys)
      found = {} #: Hash[String, String]
      texts.sort.each do |path, text|
        next unless path.match?(%r{\Aconfig/routes(?:\.rb\z|/)}) || text.match?(DRAWING)

        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          # The value under a key of the path is what the path has to match.
          next if node.is_a?(Prism::AssocNode) && node.key.is_a?(Prism::SymbolNode) && %w[constraints requirements].include?(node.key.unescaped)

          nodes.concat(node.compact_child_nodes)
          place = "#{path}:#{node.location.start_line}"
          case node
          when Prism::AssocSplatNode then keys.each { found[_1] ||= place }
          when Prism::AssocNode
            next if held?(node.value)

            key = node.key
            if key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode) then found[key.unescaped] ||= place if keys.include?(key.unescaped)
            elsif !key.is_a?(Prism::ConstantReadNode) && !key.is_a?(Prism::ConstantPathNode) then keys.each { found[_1] ||= place }
            end
          when Prism::CallNode
            keys.each { found[_1] ||= place } if node.receiver.nil? && options?(node)
          end
        end
      end
      found
    end

    # Whether a call of a route takes its options from a value: the last of
    # its arguments, where that is no path and no name.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.options?(call)
      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      last = given.last
      return false if last.nil? || !DRAWS.include?(call.name) || (given.one? && !%i[scope defaults with_options].include?(call.name))

      [Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::CallNode, Prism::ForwardingArgumentsNode].any? { last.is_a?(_1) }
    end

    # Whether a value is written out and is of a class that a request holds.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.held?(node)
      case node
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::IntegerNode, Prism::FloatNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode then true
      else false
      end
    end

    # @rbs node: Prism::Node
    # @rbs quiet: Set[Prism::Node]
    #: (Prism::Node, Set[Prism::Node]) -> bool
    def self.opens?(node, quiet)
      case node
      when Prism::CallNode then WORDS.include?(node.name.to_s) || (SOURCES.include?(node.name) && !quiet.include?(node))
      when Prism::DefNode then WORDS.include?(node.name.to_s) || SOURCES.include?(node.name) || node.name == :presence
      when Prism::SymbolNode, Prism::StringNode then !quiet.include?(node) && (WORDS.include?(node.unescaped) || NAMED.include?(node.unescaped))
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode, Prism::CallTargetNode
        WORDS.include?((node.is_a?(Prism::CallTargetNode) ? node.name : node.write_name).to_s)
      else false
      end
    end
  end
end
