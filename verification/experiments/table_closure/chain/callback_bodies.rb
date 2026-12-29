# frozen_string_literal: true

require_relative "callback_results"
require_relative "pinned_dispatch"

module Chain
  class CallbackBodies < CallbackResults
    def edge(target,kind,key,expr,requires = [])
      @owners ||= {}.compare_by_identity
      @owners[expr] = key if Prism::CallNode === expr
      super
    end

    def setup(root,project)
      @reader = PinnedDispatch.new(root,project)
      @modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
    end

    def lookup(call)
      dest = origin(call,@owners.fetch(call))
      return :receiver unless dest
      kind,owner,info = FieldLookup.first(@modules,dest)
      return :no_index unless owner && info[2] == owner.last
      if kind == :gem
        return @reader.body(owner,info) ? :pinned : :opaque
      end
      return :application if kind == :app && defs.fetch(owner,[]).one?
      :opaque
    end

    def classify_result(edges)
      family,_ = super
      return [family,:deferred] unless %i[other format].include?(family)
      kinds = edges.select(&:stop).map { |edge| lookup(@calls.fetch(edge)) }.uniq
      [family,kinds.one? ? kinds.first : :mixed]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallbackBodies.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  scans.each_with_index { |scan,i| scan.setup(*pairs[i]) }
  Chain::CallbackBodies.report(data,scans)
end
