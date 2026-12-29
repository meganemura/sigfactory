# frozen_string_literal: true

require_relative "constant_roots"

module Chain
  class ConstantScopes < ConstantRoots
    def scan(node,owner=nil,eigen=false)
      @stack ||= []
      @nesting ||= {}
      pushed = node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
      if pushed
        raw = node.constant_path.slice
        @stack << (raw.start_with?("::") ? raw : "#{owner}::#{raw}").delete_prefix("::")
      end
      @nesting[node] = [@stack.dup,eigen] if node.is_a?(Prism::DefNode)
      super
    ensure
      @stack.pop if pushed
    end

    def screen(node,call,modules)
      stack,eigen = @nesting.fetch(node)
      return :singleton if eigen
      call = call.receiver while call.receiver.is_a?(Prism::CallNode)
      name = call.receiver.slice
      first = name.split("::").first
      return :lexical if stack.any? { |scope| modules.key?("#{scope}::#{first}") }
      chain = modules.dig(stack.last,"objects")
      return :no_chain unless chain&.any?
      return :ancestor if chain.any? { |scope| modules.key?("#{scope}::#{first}") }
      return :missing unless modules.key?(name)
      kind,_,info = FieldLookup.first(modules,["::#{name}",true,call.name.to_s])
      info && info[2] == call.name.to_s && info[1].is_a?(Integer) ? kind : :unlocated
    end

    def self.groups(root,project,ids)
      candidates = super.select { |_,kind| kind == :ambiguous }
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      scan.defs.filter_map do |key,nodes|
        id = scan.method_id(key)
        next unless candidates.key?(id)
        kinds = producer(nodes.first,*key.take(2),{}) do |calls|
          calls.map { scan.screen(nodes.first,_1,modules) }.uniq
        end
        [id,kinds.one? ? kinds.first : :mixed]
      end.to_h
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::ConstantScopes.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::ConstantScopes.trials(data,groups), pairs.map(&:last))
end
