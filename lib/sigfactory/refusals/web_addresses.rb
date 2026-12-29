# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"
require_relative "temp_paths"

module Sigfactory
  # The parts of a URI whose text is an address on the web:
  #
  #     uri = URI("https://api.example.com/v1/#{id}")
  #     Net::HTTP.start(uri.host, uri.port) { |http| http.get(uri.request_uri) }
  #
  # The signatures give a String or nil for each part, since `mailto:` has no
  # host, and no `request_uri` at all, since the class of the URI is any. A
  # text that starts with `https://` parses to a URI::HTTPS with a scheme, a
  # host, and a path, or it raises, whatever follows: a host that is left out
  # is an empty String. `edits` writes each such read as one without the nil,
  # and the checker says what is left of its refusals (LiteralShapes), so a
  # misspelled call stays refused.
  #
  # The address is the value of a local, or of a constant that the file writes
  # once, or stands in front of the call itself. The code in front of a read of
  # a local may only ask it, set a part that this says nothing of, or hand it
  # to Net::HTTP. After any other use the finding stays, as TempPaths has it,
  # whose walk this shares.
  #
  # It is pure: a tree in, the places of its text and what to write there out.
  # It knows Prism and nothing of Steep or files.
  class WebAddresses < TempPaths
    CALLED = /\bURI\b/ #: Regexp
    WEB = %r{\Ahttps?://}i #: Regexp

    PARTS = %i[host hostname path scheme request_uri].freeze #: Array[Symbol]

    # What sets a part of the URI and leaves the others.
    SETS = %i[query= fragment= port= user= password= userinfo=].freeze #: Array[Symbol]

    # What asks the URI and leaves it as it is.
    ASKS = %i[
      host hostname path scheme request_uri port query fragment user password userinfo opaque origin authority default_port to_s to_str inspect hash == != === eql? equal?
      + - merge route_to route_from dup clone freeze frozen? is_a? kind_of? instance_of? respond_to? nil? present? blank? absolute? absolute relative? hierarchical? open read
    ].freeze #: Array[Symbol]

    PARSES = %w[URI ::URI].freeze #: Array[String]
    BUILDS = %w[URI::HTTP URI::HTTPS ::URI::HTTP ::URI::HTTPS].freeze #: Array[String]

    # @rbs @constants: Hash[Symbol, Array[Prism::Node]]
    # @rbs @bodies: Hash[Prism::Node, Prism::Node]

    # @rbs program: Prism::Node
    #: (Prism::Node) -> void
    def initialize(program)
      super
      @constants = Hash.new { |found, name| found[name] = [] }
      @bodies = Hash.new.compare_by_identity
    end

    #: () -> Array[FilteredLists::place]
    def edits
      all = ways(@program, [])
      all.each do |way|
        node = way.last
        case node
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode
          @constants[node.name] << node
          body = way.reverse.find { SCOPES.include?(_1.class) }
          @bodies[node] = body if body
        when Prism::ConstantPathWriteNode, Prism::ConstantPathTargetNode
          # `Rates::BASE = value` writes the constant too.
          name = node.is_a?(Prism::ConstantPathWriteNode) ? node.target.name : node.name
          @constants[name] << node if name
        end
      end
      all.filter_map do |way|
        call = way.last
        next unless call.is_a?(Prism::CallNode) && PARTS.include?(call.name) && call.arguments.nil? && call.block.nil? && !call.safe_navigation?
        next if call.location.start_line != call.location.end_line

        uri = call.receiver or next
        around = way.reverse.find { SCOPES.include?(_1.class) } || @program
        next unless uri.is_a?(Prism::LocalVariableReadNode) ? there?(uri, call, ways(around, [])) : address?(uri)

        # The class that has a request_uri is known here and not to the checker.
        read = call.name == :request_uri ? "#{uri.slice}.port;::URI::HTTPS.build({}).request_uri" : call.slice
        FilteredLists.over(call.location, "(#{read}||::Kernel.raise)")
      end
    end

    private

    # Where a write that gives the local such an address ends, or nil for any
    # other write.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Integer?
    def start(way)
      node = way.fetch(-1)
      node.location.end_offset if node.is_a?(Prism::LocalVariableWriteNode) && address?(node.value)
    end

    # Whether the read of the local leaves the parts as they are.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def keeps?(way)
      read, call, above = way[-1], way[-2], way[-3]
      if call.is_a?(Prism::CallNode) && read.equal?(call.receiver)
        return ASKS.include?(call.name) || SETS.include?(call.name)
      end
      return true if call.is_a?(Prism::StatementsNode) && above.is_a?(Prism::EmbeddedStatementsNode)

      call.is_a?(Prism::ArgumentsNode) && above.is_a?(Prism::CallNode) && above.receiver&.slice.to_s.match?(/\A(?:::)?Net::HTTP\b/)
    end

    # Whether the node gives a URI on the web.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def address?(node)
      node = held(node)
      node = node.receiver if node.is_a?(Prism::CallNode) && node.name == :freeze && node.arguments.nil?
      return false unless node.is_a?(Prism::CallNode) && node.block.nil? && !node.safe_navigation?

      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      return false unless given.one?

      if node.name == :build && BUILDS.include?(node.receiver&.slice)
        pairs = given.first
        host = pairs.elements.find { _1.is_a?(Prism::AssocNode) && (key = _1.key).is_a?(Prism::SymbolNode) && key.unescaped == "host" } if pairs.is_a?(Prism::KeywordHashNode) && pairs.elements.all?(Prism::AssocNode)
        value = held(host.value) if host.is_a?(Prism::AssocNode)
        return value.is_a?(Prism::StringNode) || value.is_a?(Prism::InterpolatedStringNode)
      end
      parsed = node.receiver.nil? ? node.name == :URI : (node.name == :parse && PARSES.include?(node.receiver&.slice))
      parsed && web?(given.first)
    end

    # Whether the text starts as an address on the web.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def web?(node)
      node = held(node)
      case node
      when Prism::StringNode then WEB.match?(node.unescaped)
      when Prism::InterpolatedStringNode
        first = node.parts.first
        return WEB.match?(first.unescaped) if first.is_a?(Prism::StringNode)

        body = first.statements&.body if first.is_a?(Prism::EmbeddedStatementsNode)
        only = body&.first
        body&.one? && only.is_a?(Prism::ConstantReadNode) && web?(only) || false
      else false
      end
    end

    # What the node stands for: the value of a constant that the file writes
    # once, without a `freeze` on a text, or the node itself.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def held(node)
      if node.is_a?(Prism::ConstantReadNode)
        only, *more = @constants.fetch(node.name, [])
        # A read outside the class that writes it may find another one.
        inside = @bodies.fetch(only, @program).location if only
        read = node.location.start_offset
        near = inside && read >= inside.start_offset && read < inside.end_offset
        node = near && only.is_a?(Prism::ConstantWriteNode) && more.empty? && !only.value.is_a?(Prism::ConstantReadNode) ? only.value : nil
      end
      node = node.receiver if node.is_a?(Prism::CallNode) && node.name == :freeze && node.arguments.nil?
      node
    end
  end
end
