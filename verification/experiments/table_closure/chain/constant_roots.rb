# frozen_string_literal: true

require_relative "receiver_origins"

module Chain
  class ConstantRoots < ReceiverOrigins
    def self.lookup(call,modules)
      call = call.receiver while call.receiver.is_a?(Prism::CallNode)
      spelling = call.receiver.slice
      name = spelling.delete_prefix("::")
      return :unknown unless name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      unless spelling.start_with?("::")
        return :ambiguous if modules.keys.any? { _1.end_with?("::#{name}") }
      end
      return :unknown unless modules.key?(name)
      kind,dest,info = FieldLookup.first(modules,["::#{name}",true,call.name.to_s])
      return :unlocated unless dest && info[2] == call.name.to_s && info[1].is_a?(Integer)
      kind
    end

    def self.groups(root,project,ids)
      candidates = super.select { |_,kind| %i[constant constant_chain].include?(kind) }
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      scan.defs.filter_map do |key,nodes|
        id = scan.method_id(key)
        next unless candidates.key?(id)
        kinds = producer(nodes.first,*key.take(2),{}) do |calls|
          calls.map { lookup(_1,modules) }.uniq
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
  groups = pairs.map.with_index { |pair,i| Chain::ConstantRoots.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::ConstantRoots.trials(data,groups), pairs.map(&:last))
end
