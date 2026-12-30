# frozen_string_literal: true

require_relative "normal_results"

module Chain
  class TailReviews < NormalResults
    def certify(id,edges,token)
      edge = edges.first
      return :shape unless edge.kind==:return && edge.source && edge.requires.include?(:dispatch) && edge.requires.include?(:lexical_self) &&
        token=="dispatch:"+JSON.generate([id,0]) && edges.drop(1).all? { |e| e.kind==:gate }
      hits = @targets.fetch(id,[])
      return :body unless hits.one?
      key,d,path = hits.first
      return :singleton if key[1]
      call = d.body.body.last if Prism::StatementsNode===d.body
      return :tail unless Prism::CallNode===call && (!call.receiver || Prism::SelfNode===call.receiver) &&
        !call.block && !call.attribute_write? && !call.safe_navigation? && call.name!=:method_missing &&
        !Requirements::REFLECTION.include?(call.name)
      return :control if ResponseRoute.nodes(d).any? { |n| Prism::ReturnNode===n || Prism::SuperNode===n }
      verify_call(key,d,path,call,edge)
    end

    def verify_call(key,d,path,call,edge,eigen:false)
      owner = key.first.delete_prefix("::")
      hosts = eigen ? @modules.filter_map { |h,mod| h if mod.fetch("itself",[]).include?("<#{owner}>") } : @hosts.fetch(owner,[])
      return :hosts if hosts.empty?
      return :hosts if eigen && !hosts.include?(owner)
      name = call.name.to_s
      hosts.each do |h|
        return :caller unless lookup(h,eigen,key.last)==[owner,eigen,[path,d.location.start_line,key.last]]
        result = verify_destination(h,eigen,name,edge)
        return result unless result==:verified
      end
      :verified
    end

    def verify_destination(h,eigen,name,edge)
      target,side,info = lookup(h,eigen,name)
      return :lookup unless target
      dest = ["::#{target}",side,name]
      if edge.source.start_with?("external:")
        return :provider unless edge.source=="external:"+JSON.generate([dest,nil])
        return :location unless info==0 || (Array===info && info[2]==name && info.first.to_s.start_with?("/runbox/gems/") &&
          @pins&.pinned_source(info.first).is_a?(Array))
      else
        return :source unless edge.source==method_id(dest)
        matches = @targets.fetch(edge.source,[])
        return :location unless matches.one? && info==[matches.first.last,matches.first[1].location.start_line,name]
      end
      :verified
    end

    def apply(model)
      g = Graph.new
      g.rows.merge!(model.graph.rows)
      g.rows.each do |id,edges|
        edges.each do |gate|
          next unless gate.kind==:gate && gate.source.to_s.start_with?("dispatch:")
          token = gate.source
          audit[[id,token]] = certify(id,edges,token)
          next unless audit[[id,token]]==:verified
          proof = edges.first.with(requires:edges.first.requires | gate.requires | %i[fixed_definitions host_coverage tail_review])
          g.rows[id] = [proof]+edges.drop(1).reject { |e| e.source==token }
        end
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,g)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
