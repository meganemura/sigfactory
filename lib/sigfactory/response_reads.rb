# frozen_string_literal: true
# rbs_inline: enabled

require_relative "trees"

module Sigfactory
  # Identify the read in a request followed immediately by a response
  # read. The caller must first establish which verbs complete a request
  # and that both calls use the runner's session. Neither the selector
  # nor a declaration alone proves these facts.
  class ResponseReads
    RUNNER = "::ActionDispatch::Integration::Runner"
    VERBS = %i[get post put patch delete head].freeze #: Array[Symbol]

    OWNER = "ActionDispatch::Integration::Runner"
    SESSION = "ActionDispatch::Integration::Session"
    FORWARD = "#{OWNER}#method_missing"
    RESPONSE = "#{OWNER}#response"

    # A successful call alone does not establish that Rails performed
    # the request. The generated runner method and the session helper
    # must both be intact, independently for each verb.
    #: (Facts, Array[Contracts::Contract], Hash[String, String]) -> Array[Symbol]
    def self.verbs(facts, contracts, written)
      return [] unless facts.check_tests && !written.key?(RESPONSE)
      return [] unless facts.outside&.any? { _1.namespace.name == "ActionDispatch::TestResponse" }
      typed = facts.typed_methods or return []
      return [] unless typed.any? do |entry|
        entry.owner == SESSION && entry.name == "response" && entry.state == "defined" &&
          entry.reads == "@response" && entry.ahead.empty?
      end

      held = Contracts.standing(contracts.select { _1.name.start_with?("actionpack/integration_readers:") }, facts.bodies)
        .select(&:stands?).map(&:contract)
      return [] unless held.any? { _1.forwards.include?(FORWARD) }
      return [] unless held.any? { _1.answered.any? { |answer| answer.owner == OWNER && answer.name == "response" && answer.reads == "#{SESSION}#response" } }

      held.flat_map(&:typed).filter_map do |member|
        next unless member.owner == OWNER && %w[get post].include?(member.name) && member.defined_by
        next if written.key?(member.method_name)
        direct = facts.bodies&.any? do |body|
          body.gem == member.gem && body.path == member.path && body.key == "#{member.method_name}@0" && body.state == "active"
        end
        next unless typed.any? do |entry|
          entry.owner == OWNER && entry.name == member.name && entry.state == "defined" && entry.ahead.empty? &&
            entry.gem == member.gem && entry.path == member.path &&
            ((entry.defined_as == "statement" && entry.defined_by == member.defined_by) || (entry.defined_as == "def" && direct == true))
        end

        member.name.to_sym
      end
    end

    # @rbs @verbs: Array[Symbol]
    # @rbs @sites: Hash[[Integer, Integer, String], Array[Hash[String, untyped]]]

    #: (Array[Symbol], Array[Hash[String, untyped]]) -> void
    def initialize(verbs, calls)
      @verbs = verbs & VERBS
      @sites = calls.group_by { |call| [call.dig("start", "line"), call.dig("start", "column"), call["method_name"]] }
    end

    #: (String) -> Array[Prism::CallNode]
    def reads(text)
      result = [] #: Array[Prism::CallNode]
      each_read(text) { |_, read| result << read }
      result
    end

    # The synthetic guard follows a complete line. Its local occupies
    # exactly the eight bytes of the original response send.
    Move = Data.define(
      :line, #: Integer
      :column, #: Integer
      :offset, #: Integer
      :read, #: Prism::CallNode
      :local #: String
    )

    class Move
      #: () -> String
      def prefix = "; #{local} = "

      #: () -> String
      def guard = "#{prefix}response; case #{local}; when ::ActionDispatch::TestResponse; else; raise; end"

      #: (Hash[String, untyped]) -> Hash[String, untyped]?
      def original(call)
        start = call["start"]
        return call unless start["line"] == line && start["column"] >= column
        return call if start["column"] >= column + guard.length
        return unless call["method_name"] == "response" && start["column"] == column + prefix.length

        loc = read.location
        call.merge("start" => { "line" => loc.start_line, "column" => loc.start_character_column },
                   "end" => { "line" => loc.end_line, "column" => loc.end_character_column })
      end
    end

    #: (String, Array[Move]) -> String
    def self.written(text, moves)
      bytes = text.b
      moves.each { |move| bytes[move.read.location.start_offset, 8] = move.local }
      moves.sort_by(&:offset).reverse_each { |move| bytes.insert(move.offset, move.guard) }
      bytes.force_encoding(text.encoding)
    end

    #: (String) -> Array[Move]
    def moves(text)
      result = [] #: Array[Move]
      lines = text.lines
      each_read(text) do |before, read|
        loc = before.location
        next unless read.location.start_line > loc.end_line
        next unless lines.fetch(loc.end_line - 1).chomp.length == loc.end_character_column
        next if loc.slice.include?("<<")
        next if read.location.start_line > 999999

        local = "_r%06d" % read.location.start_line
        next if text.include?(local)

        result << Move.new(line: loc.end_line, column: loc.end_character_column, offset: loc.end_offset, read:, local:)
      end
      result
    end

    #: (String) { (Prism::CallNode, Prism::CallNode) -> void } -> void
    def each_read(text, &block)
      return if @verbs.empty? || !text.include?("response")

      tree = Trees.of(text)
      return unless tree.success?

      Trees.nodes(tree.value).each do |seq|
        next unless seq.is_a?(Prism::StatementsNode)

        seq.body.each_cons(2) do |before, after|
          next unless before.is_a?(Prism::CallNode) && @verbs.include?(before.name) && after
          owner = runner(before) or next

          read = first(after)
          yield before, read if read && read.name == :response && read.slice == "response" && runner(read) == owner
        end
      end
    end

    private

    #: (Prism::CallNode) -> String?
    def runner(node)
      return if node.receiver || node.block || node.safe_navigation?

      at = node.location
      entries = @sites[[at.start_line, at.start_character_column, node.name.to_s]]
      return unless entries && entries.one?

      entry = entries.fetch(0)
      owner = entry["self_type"]
      return unless owner.is_a?(String) && owner.match?(/\A(?:::[A-Z]\w*)+\z/)
      return unless entry["receiver_type"] == "self"

      owner if entry["kind"] == "typed" && entry["method_decls"] == ["#{RUNNER}##{node.name}"] &&
        entry.dig("end", "line") == at.end_line && entry.dig("end", "column") == at.end_character_column
    end

    # In assert_equal 200, response.status the literal cannot change
    # the session. An earlier call or even a constant lookup can.
    #: (Prism::Node) -> Prism::CallNode?
    def first(node)
      case node
      when Prism::LocalVariableWriteNode then first(node.value)
      when Prism::CallNode
        receiver = node.receiver
        return first(receiver) if receiver
        return node if node.name == :response

        argument = node.arguments&.arguments&.find do |arg|
          case arg
          when Prism::LocalVariableReadNode, Prism::IntegerNode, Prism::FloatNode, Prism::SymbolNode,
               Prism::StringNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode then false
          else true
          end
        end
        first(argument) if argument
      end
    end
  end
end
