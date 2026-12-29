# frozen_string_literal: true

require_relative "root_overlap"
require_relative "expression_flow"

module Chain
  class MissingSends < ExpressionFlow
    def receiver_request(recv,key,name)
      request = super
      @contexts ||= {}.compare_by_identity
      @contexts[request] = key
      request
    end

    def reason(request,modules)
      call = @roots.fetch(request)
      return :other unless Prism::CallNode === call
      return :safe if call.safe_navigation?
      return :block if call.block
      return :assignment if call.attribute_write?
      dest = origin(call,@contexts.fetch(request))
      return :no_destination unless dest
      return :constructor if dest.last == "initialize"
      return :app if defs.key?(dest)
      kind,owner,info = FieldLookup.first(modules,dest)
      return kind unless owner
      info[2] == dest.last ? :indexed : :alias
    end

    def survey(project,row,run)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      RootOverlap.groups(row,run).filter_map do |id,(group,paired,n)|
        next unless group == :send
        reasons = run[5].fetch(id).reject(&:first).map { |r| reason(r,modules) }.uniq
        [n == 1,paired,reasons.one? ? reasons.first : :mixed]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::MissingSends.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  p pairs.flat_map.with_index { |pair,i| scans[i].survey(pair.last,data[i],runs[i]) }.tally
end
