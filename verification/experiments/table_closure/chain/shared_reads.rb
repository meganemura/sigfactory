# frozen_string_literal: true

require_relative "call_shapes"

module Chain
  class SharedReads
    def self.index(node)
      parts = ResponseRoute.nodes(node)
      calls = parts.grep(Prism::CallNode)
      dynamic = parts.any? { |n| %i[block_node lambda_node singleton_class_node].include?(n.type) } ||
        parts.grep(Prism::DefNode).size > 1 || calls.any? { |c| %i[binding eval local_variable_set].include?(c.name) }
      calls.to_h do |call|
        recv = call.receiver
        status = case recv
                 when Prism::LocalVariableReadNode
                   peers = calls.select { |c| Prism::LocalVariableReadNode === c.receiver && c.receiver.name == recv.name }
                   stores = parts.select { |n| n.type.to_s.match?(/\Alocal_variable_.*(write|target)_node\z/) && n.name == recv.name }
                   if peers.map(&:name).uniq.size < 2 then :one_name
                   elsif dynamic then :scope
                   elsif stores.empty? then :stable
                   elsif stores.one? && Prism::LocalVariableWriteNode === stores.first &&
                       node.body.is_a?(Prism::StatementsNode) && node.body.body.include?(stores.first) &&
                       peers.all? { |p| p.location.start_offset >= stores.first.location.end_offset }
                     :stable
                   else :write end
                 when Prism::InstanceVariableReadNode then :field
                 when Prism::CallNode then :send
                 else :other end
        [call,status]
      end
    end

    def self.report(pairs,projects = pairs.map(&:last), select: :stable)
      groups = Hash.new { |h,k| h[k] = Set.new }
      pairs.each_with_index do |pair,i|
        run,scan = CallShapes.collect_flow(*pair)
        map = {}.compare_by_identity
        scan.defs.values.flatten.each { |node| map.merge!(index(node)) }
        row = MemoSources.connect(PaidLimits.prepare([run]),[run]).first
        row[1].grep_v(/^m:.*#initialize$/).each do |id|
          next unless row.first.rows.fetch(id,[]).any? { |e| row[3].include?(e.source) }
          requests = run[5].fetch(id,[])
          states = requests.map do |req|
            map.fetch(scan.call_sites(req)&.last,:missing)
          end
          states << :memo if states.empty?
          key = %i[stable write scope one_name field send other missing memo].find { |s| states.include?(s) }
          groups[key] << [i,id]
          yield i,id,requests,scan,map if block_given? && key == select
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end

Chain::SharedReads.report(ARGV.each_slice(2).to_a) if $PROGRAM_NAME == __FILE__
