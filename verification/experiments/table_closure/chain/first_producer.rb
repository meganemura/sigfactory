# frozen_string_literal: true

require_relative "receiver_origins"
require_relative "signed_inputs"

module Chain
  class FirstProducer < ReceiverOrigins
    def evidence(call,key,modules,index)
      call = call.receiver while call.receiver.is_a?(Prism::CallNode)
      name = call.name.to_s
      kind,dest,info = FieldLookup.first(modules,[*key.take(2),name])
      return :unknown unless dest && info.last == name && info[1].is_a?(Integer)
      return :signature if index.signed?(dest)
      nodes = defs.fetch(dest,[])
      if nodes.one?
        body = nodes.first.body
        if body.is_a?(Prism::StatementsNode) && body.body.one? && Binding::LITERALS.key?(body.body.first.type)
          return :literal
        end
        return :source
      end
      kind == :gem ? :gem : :other
    end

    def self.groups(root,project,ids)
      candidates = super.select { |_,kind| kind == :self_chain }
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      index = SignedInputs.load(Gem.loaded_specs.fetch("rbs").full_gem_path)
      scan.defs.filter_map do |key,nodes|
        id = scan.method_id(key)
        next unless candidates.key?(id)
        kinds = producer(nodes.first,*key.take(2),{}) do |calls|
          calls.map { scan.evidence(_1,key,modules,index) }.uniq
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
  groups = pairs.map.with_index { |pair,i| Chain::FirstProducer.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::FirstProducer.trials(data,groups), pairs.map(&:last))
end
