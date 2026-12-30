# frozen_string_literal: true

require_relative "store_sources"

module Chain
  class LocalSources < StoreSources
    def required_evidence = :local_sources

    def local(node,ctx)
      body = ctx.last
      flow = @flows.fetch(body) { @flows[body] = OrderedSlice.analyze(body) }
      origins = flow&.values&.fetch(node,nil)
      events[@current] << :local_use
      throw :stop,:flow unless origins && !origins.empty?
      throw :stop,:capture if origins.include?(:unknown)
      throw :stop,:cycle if origins.include?(node)
      @needs.merge(%i[ordered_slice local_sources])
      events[@current] << :joined if origins.size>1
      origins.flat_map do |origin|
        case origin
        when ExitSlice::Param then incoming(origin.name,ctx)
        when :nil then ["nil"]
        else operand(origin,ctx)
        end
      end.uniq
    end
  end
end
