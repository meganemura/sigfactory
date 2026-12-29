# frozen_string_literal: true

require_relative "through_options"

module Chain
  class ThroughChain < ThroughOptions
    def self.inflections(tree)
      return {} unless tree && tree.statements.body.one?
      call = tree.statements.body.first
      return {} unless call.is_a?(Prism::CallNode) && call.name == :inflections &&
                       call.receiver&.slice == "ActiveSupport::Inflector" && call.arguments&.slice == ":en"
      block = call.block
      return {} unless block.is_a?(Prism::BlockNode) && block.body.is_a?(Prism::StatementsNode)
      param = block.parameters&.parameters&.requireds
      return {} unless param&.one? && param.first.is_a?(Prism::RequiredParameterNode)
      pairs = {}
      block.body.body.each do |node|
        return {} unless node.is_a?(Prism::CallNode) && node.name == :irregular && !node.block &&
                         node.receiver.is_a?(Prism::LocalVariableReadNode) && node.receiver.name == param.first.name
        args = node.arguments&.arguments
        return {} unless args&.size == 2 && args.all? { _1.is_a?(Prism::StringNode) && _1.unescaped.match?(/\A[a-z]+\z/) }
        singular, plural = args.map(&:unescaped)
        return {} if pairs.key?(singular) || pairs.value?(plural)
        pairs[singular] = plural
      end
      pairs
    end

    def initialize(tree, modules, inflections = {})
      super(tree, modules)
      @irregular = inflections
    end

    def plural_name(stem) = @irregular.fetch(stem) { super }

    def resolve(owner, reader, visiting = Set.new)
      token = [owner, reader]
      return :cycle if visiting.include?(token)
      calls = @links.fetch(token, [])
      return :missing if calls.empty?
      return :ambiguous unless calls.one?
      return :extension if calls.first.block
      if calls.first.name == :belongs_to
        return endpoint(owner, reader, {})
      end
      direct = intermediate(owner, reader)
      return target(reader, direct, true) || :model if direct
      opts = outer(owner, reader)
      return :outer unless opts && opts["through"].is_a?(Prism::SymbolNode)
      path = visiting | [token]
      middle = resolve(owner, opts["through"].unescaped, path)
      return middle unless middle.is_a?(String)
      source = opts["source"]
      return :source if source && !source.is_a?(Prism::SymbolNode)
      keys = @links.keys.filter_map do |klass, key|
        next unless klass == middle
        key if source ? key == source.unescaped : key == reader || plural_name(key) == reader
      end
      return :source unless keys.one?
      return endpoint(middle, keys.first, opts) if opts["source_type"]
      result = resolve(middle, keys.first, path)
      explicit = opts["class_name"]
      return :mismatch if explicit && !(explicit.is_a?(Prism::StringNode) && explicit.unescaped == result)
      result
    end

    def audit(tree, modules)
      prior = ThroughOptions.new(tree, modules)
      rows = []
      prior.summary do |owner, reader, before|
        after = resolve(owner, reader)
        if before.is_a?(String)
          raise "Changed prior target" unless after == before
          rows << :retained
        else
          rows << [before, after.is_a?(String) ? :added : after]
        end
      end
      rows.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    tree = Prism.parse(Input.read(root)).value
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    file = File.join(root, "config/initializers/inflections.rb")
    rules = File.file?(file) ? Chain::ThroughChain.inflections(Prism.parse_file(file).value) : {}
    p Chain::ThroughChain.new(tree, modules, rules || {}).audit(tree, modules)
  end
end
