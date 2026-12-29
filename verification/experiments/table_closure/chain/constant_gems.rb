# frozen_string_literal: true

require_relative "constant_roots"
require_relative "gem_evidence"

module Chain
  class ConstantGems < ConstantRoots
    def self.evidence(call,modules,reader)
      call = call.receiver while call.receiver.is_a?(Prism::CallNode)
      _,dest = FieldLookup.first(modules,[call.receiver.slice,true,call.name.to_s])
      signature,shape = reader.inspect_token("external:" + JSON.generate([dest,nil]))
      signature == :concrete ? :signature : shape || :unavailable
    end

    def self.groups(root,project,ids)
      candidates = super.select { |_,kind| kind == :gem }
      reader = GemEvidence.new(project)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      scan.defs.filter_map do |key,nodes|
        id = scan.method_id(key)
        next unless candidates.key?(id)
        kinds = producer(nodes.first,*key.take(2),{}) do |calls|
          calls.map { evidence(_1,modules,reader) }.uniq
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
  groups = pairs.map.with_index { |pair,i| Chain::ConstantGems.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::ConstantGems.trials(data,groups), pairs.map(&:last))
end
