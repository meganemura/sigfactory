# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"
require_relative "loaded_files"

module Sigfactory
  # Pure: a Ruby text in, the patterns of the files it may run out, as
  # `config/*.rb` for `Dir["#{root}/config/*.rb"].each { load _1 }`. What the
  # text does not spell is a star, and a star takes folders too. Where a call
  # runs a file and the text tells nothing of its path, the answer is EVERY,
  # which any path matches.
  #
  # It knows Prism and nothing of files.
  class RunPatterns
    EVERY = "*" #: String

    # The methods of Ruby that run the file they are given.
    RUNS = %i[load require require_relative import].to_set.freeze #: Set[Symbol]

    # The methods that run each file of what they are given, in a library.
    TAKES = %i[require_all load_path definition_file_paths parse_file].to_set.freeze #: Set[Symbol]

    # The methods that give the files of a folder.
    LISTS = %i[[] glob children entries each_child find foreach each_entry].to_set.freeze #: Set[Symbol]

    # The methods that give a text, which an eval may run.
    READS = %i[read binread readlines open].to_set.freeze #: Set[Symbol]
    EVALS = %i[eval instance_eval class_eval module_eval].to_set.freeze #: Set[Symbol]

    # What calls a method that its argument names.
    SENDS = %i[send public_send __send__ method].to_set.freeze #: Set[Symbol]

    # What builds a path out of others.
    BUILDS = %i[join expand_path + / to_s to_path freeze sort].to_set.freeze #: Set[Symbol]

    # @rbs text: String
    #: (String) -> Array[String]
    def self.of(text)
      return [] unless text.match?(/\b(?:#{(RUNS + TAKES + EVALS).join("|")})\b/o)

      parsed = Trees.parse(text)
      parsed.success? ? new(parsed.value).patterns : []
    end

    # @rbs @nodes: Array[Prism::Node]
    # @rbs @writes: Hash[Symbol, Array[Prism::Node]]
    # @rbs @seen: Set[Symbol]
    # @rbs @lists: Array[String]
    # @rbs @given: Set[Symbol]

    # @rbs tree: Prism::Node
    #: (Prism::Node) -> void
    def initialize(tree)
      @nodes = [tree]
      @nodes.each { @nodes.concat(_1.compact_child_nodes) }
      @writes = {}
      @nodes.each do |node|
        case node
        when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::ConstantWriteNode
          (@writes[node.name] ||= []) << node.value
        end
      end
      @seen = Set.new
      @given = given
      @lists = calls(LISTS).filter_map { |call| list(call) }
    end

    #: () -> Array[String]
    def patterns
      found = calls(RUNS).flat_map do |call|
        # `YAML.load(text)` and `params.require(:order)` run no file, and a
        # call with no argument is the app's own method.
        first = call.arguments&.arguments&.first
        first.nil? || !own?(call.receiver) || own_method?(call) ? [] : run(first)
      end
      found.concat(calls(TAKES).flat_map { |call| (call.arguments&.arguments || []).map { "#{shape(_1)}*" } })
      found.concat(sent)
      found.concat(calls(READS).filter_map { |call| (first = call.arguments&.arguments&.first) && shape(first) }) unless calls(EVALS).empty?
      found.uniq.reject { _1.start_with?("gem:") }
    end

    # Adjacent strings are one literal even though Prism represents
    # them with the same node as interpolation. Only join known parts.
    # @rbs node: Prism::Node
    # @rbs directory: String
    # @rbs array_separator: String
    #: (Prism::Node, String, ?String) -> String?
    def self.written_path(node, directory, array_separator = "/")
      case node
      when Prism::StringNode then return node.unescaped
      when Prism::EmbeddedStatementsNode, Prism::ParenthesesNode
        body = node.is_a?(Prism::EmbeddedStatementsNode) ? node.statements : node.body
        return written_path(body.body.fetch(0), directory, array_separator) if body.is_a?(Prism::StatementsNode) && body.body.size == 1

        return nil
      when Prism::ArrayNode
        # Array#join uses its delimiter at every nesting level.
        parts = node.elements
        separator = array_separator
      when Prism::SplatNode
        expression = node.expression
        return expression && written_path(expression, directory, array_separator)
      when Prism::InterpolatedStringNode
        parts = node.parts
        separator = ""
      when Prism::CallNode
        return directory if node.name == :__dir__ && node.receiver.nil?
        return "." if node.name == :root && node.receiver&.slice == "Rails"

        args = node.arguments&.arguments || []
        receiver = node.receiver
        if node.name == :join && receiver.is_a?(Prism::ArrayNode)
          delimiter = args.first
          return nil if delimiter && !delimiter.is_a?(Prism::StringNode)

          return written_path(receiver, directory, delimiter.is_a?(Prism::StringNode) ? delimiter.unescaped : "")
        end
        if node.name == :join && receiver&.slice.to_s.delete_prefix("::") == "File"
          parts = args
        elsif receiver && %i[freeze to_s to_path itself].include?(node.name)
          return written_path(receiver, directory, array_separator)
        elsif node.name == :new && receiver&.slice.to_s.delete_prefix("::") == "Pathname" && args.size == 1
          return written_path(args.fetch(0), directory)
        elsif receiver && %i[+ / join].include?(node.name)
          parts = [receiver, *args]
        else
          return nil
        end
        separator = node.name == :+ && !receiver.is_a?(Prism::ArrayNode) ? "" : "/"
      else return nil
      end
      strings = parts.filter_map { written_path(_1, directory, array_separator) }
      strings.join(separator) if strings.size == parts.size
    end

    DISPATCH = /\b(?:send|__send__|public_send|method|public_method|instance_method|public_instance_method|alias_method|alias)\b(?!:)/ #: Regexp

    # For gems keep every file on an unresolved load, even beside a
    # listing that might not be its source. A template may carry Ruby.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Array[String]
    def self.for_gems(path, text)
      return [] unless text.match?(LoadedFiles::WORDS) || text.match?(DISPATCH)

      text = text.gsub(/<%#.*?%>/m, "").gsub(/<form\s[^<>%]*\bmethod\s*=/i, "") if path.end_with?(".erb")
      return [EVERY] if text.match?(DISPATCH)
      return [] unless text.match?(LoadedFiles::WORDS)

      parsed = Trees.of(text)
      return [EVERY] unless parsed.success?

      new(parsed.value).gem_patterns(path)
    end

    # @rbs path: String
    #: (String) -> Array[String]
    def gem_patterns(path)
      found = [] #: Array[String]
      @nodes.each do |node|
        case node
        when Prism::StringNode, Prism::SymbolNode
          next if node.is_a?(Prism::SymbolNode) && node.slice.end_with?(":")

          return [EVERY] if LoadedFiles::RUN_NAMES.include?(node.unescaped)
        when Prism::CallNode
          return [EVERY] if LoadedFiles::TAKES.include?(node.name)
          next unless LoadedFiles::RUNS.include?(node.name)

          arg = node.arguments&.arguments&.at(node.name == :autoload ? 1 : 0)
          # Only literal paths can reduce the set. A basename, join or
          # expand_path call can have a different receiver or body.
          if EVALS.include?(node.name)
            return [EVERY]
          elsif arg.is_a?(Prism::StringNode)
            name = arg.unescaped.squeeze("/")
            # A relative require starts beside the caller. A bare
            # require can start anywhere on the load path.
            if name.include?("\0") || name.start_with?("/") || name.match?(/[\[\]{}*?\\]/)
              return [EVERY]
            elsif node.name == :require_relative
              found << File.expand_path(name, "/#{File.dirname(path)}").delete_prefix("/")
            elsif name.split("/").include?("..")
              found << File.basename(name)
            else
              found << File.expand_path(name, "/").delete_prefix("/")
            end
          else
            return [EVERY]
          end
        end
      end
      found
    end

    private

    # @rbs names: Set[Symbol]
    #: (Set[Symbol]) -> Array[Prism::CallNode]
    def calls(names) = @nodes.filter_map { |node| node if node.is_a?(Prism::CallNode) && names.include?(node.name) }

    # The files a name handed on as a value may be given: `each(&method(:load))`.
    #: () -> Array[String]
    def sent
      named = calls(SENDS).select do |call|
        first = call.arguments&.arguments&.first
        (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) && RUNS.include?(first.unescaped.to_sym)
      end
      return [] if named.empty?

      given = named.flat_map { (_1.arguments&.arguments || []).drop(1) }
      given.empty? ? listed : given.flat_map { run(_1) }
    end

    # The files of the lists of the text, for a value that the text does not
    # follow: one that a block or a method is given.
    #: () -> Array[String]
    def listed = @lists.empty? ? [EVERY] : @lists

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def run(node)
      written = shape(node)
      return [written] unless written == EVERY

      # A list gives its paths to the block of a call. A value from anywhere
      # else, as `ENV.fetch("PATCH")`, may be any path beside the list.
      node.is_a?(Prism::ItLocalVariableReadNode) || (node.is_a?(Prism::LocalVariableReadNode) && @given.include?(node.name) && !@writes.key?(node.name)) ? listed : [EVERY]
    end

    # The names of the parameters of blocks that no def has too.
    #: () -> Set[Symbol]
    def given
      blocks = Set[:_1, :_2] #: Set[Symbol]
      defs = Set.new #: Set[Symbol]
      @nodes.each do |node|
        case node
        when Prism::BlockNode, Prism::LambdaNode then blocks.merge(node.locals)
        when Prism::DefNode then defs.merge(node.locals)
        end
      end
      blocks - defs
    end

    # The pattern of a call that lists files, nil for a call of the same name
    # on another value, as `names[0]` and `Order.find(1)`.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> String?
    def list(call)
      receiver = call.receiver
      first = call.arguments&.arguments&.first
      if receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
        return nil unless %w[Dir Pathname Find File Rake::FileList FileList].include?(receiver.slice.delete_prefix("::"))

        return first ? "#{shape(first)}#{"/*" unless call.name == :[] || call.name == :glob}" : EVERY
      end
      return nil if receiver.nil? || call.name == :[] || call.name == :find

      call.name == :glob && first ? "#{shape(receiver)}/#{shape(first)}" : ("#{shape(receiver)}/*" if call.name != :glob && first.nil?)
    end

    # The path that an expression gives, with a star for what the text does
    # not spell.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String
    def shape(node)
      case node
      when Prism::StringNode then node.unescaped
      when Prism::InterpolatedStringNode then node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : EVERY }.join
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.size == 1 ? shape(body.body.fetch(0)) : EVERY
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::ConstantReadNode then held(node.name)
      when Prism::CallNode then built(node)
      else EVERY
      end
    end

    # What the one write of a variable or a constant gives.
    # @rbs name: Symbol
    #: (Symbol) -> String
    def held(name)
      values = @writes.fetch(name, [])
      return EVERY unless values.size == 1 && @seen.add?(name)

      found = shape(values.fetch(0))
      @seen.delete(name)
      found
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> String
    def built(call)
      # `load Gem.bin_path("puma", "puma")`, as Bundler writes it, runs a gem.
      return "gem:#{call.name}" if call.name == :bin_path && call.receiver&.slice.to_s.delete_prefix("::") == "Gem"
      return EVERY unless BUILDS.include?(call.name)

      given = call.arguments&.arguments || []
      receiver = call.receiver
      return shape(receiver) if receiver && %i[to_s to_path freeze sort].include?(call.name)

      # The folder that a path is expanded in comes ahead of it.
      given = given.take(1) if call.name == :expand_path
      parts = given.map { shape(_1) }
      parts.unshift(EVERY) if receiver || parts.empty?
      parts.join(call.name == :+ ? "" : "/")
    end

    # Whether a call runs a method of the text's own, as `load(name, quiet: true)`
    # beside its def: Ruby's takes no keywords.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def own_method?(call)
      (call.arguments&.arguments || []).any?(Prism::KeywordHashNode) && @nodes.any? { _1.is_a?(Prism::DefNode) && _1.name == call.name }
    end

    # Whether a call's receiver is one that Kernel's private methods answer on.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def own?(node) = node.nil? || node.is_a?(Prism::SelfNode) || node.slice.delete_prefix("::") == "Kernel"
  end
end
