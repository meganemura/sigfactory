# frozen_string_literal: true

require_relative "block_completion"
require_relative "macro_sources"

module Chain
  class ReaderPaths < BlockCompletion
    include MacroSources

    def required_evidence = :reader_path

    def proof(id)
      @visiting = Set.new
      result = super
      throw :stop,:unused unless @needs.include?(:verified_reader)
      result
    end

    def plain_send?(node)
      Prism::CallNode===node && !node.arguments && !node.block &&
        !node.attribute_write? && !node.safe_navigation? &&
        !Requirements::REFLECTION.include?(node.name) &&
        !%i[method_missing send __send__ public_send new initialize].include?(node.name)
    end

    def invoke(host,eigen,node,depth)
      return super unless plain_send?(node)
      events[@current] << :reader_attempt
      entry = lookup(host,eigen,node.name.to_s)
      throw :stop,:reader_lookup unless entry
      if !@demand && !@visiting.empty? && !NONLOCAL.include?(node.name) &&
          (entry.last==0 || (Array===entry.last && entry.last.first.to_s.start_with?("/runbox/gems/")))
        snapshot = [@needs.dup,@sources.dup,@used.dup]
        terms = catch(:stop) { super }
        return terms if Array===terms && !terms.empty? && terms.all? { |t| complete?(t) }
        @needs,@sources,@used = snapshot
        throw :stop,terms if terms==:unverified_reader
        events[@current] << :delegated_bound
        @needs.merge(%i[external_coverage universal_return])
        return bound(node,host,eigen)
      end
      owner,side,info = entry
      return super unless Array===info && info[2]==node.name.to_s && String===info.first
      key = ["::#{owner}",side,info[2]]
      rows = @targets.fetch(method_id(key),[])
      unless rows.size==1 && rows.first.last==info.first && rows.first[1].location.start_line==info[1]
        return super if eigen || side
        terms = read_source(host,info[2],entry)
        return super unless terms
        events[@current] << :generated_reader
        @needs.merge(%i[reader_path verified_reader macro_source fixed_definitions])
        return terms
      end
      body = rows.first[1]
      return super if body.parameters || !body.body.is_a?(Prism::StatementsNode) || body.body.body.size!=1
      leaf = body.body.body.first
      if Prism::ReturnNode===leaf
        args = leaf.arguments&.arguments
        return super unless args&.size==1
        leaf = args.first
      end
      if Prism::InstanceVariableReadNode===leaf
        throw :stop,:field_scope if eigen || side || !@modules.dig(owner,"class") || owner!=host
        events[@current] << :field_reader
        @needs.merge(%i[reader_path verified_reader field_identity all_stores fixed_definitions])
        return product(field(key,leaf.name))+["nil"]
      end
      return super unless plain_send?(leaf) && (!leaf.receiver || Prism::SelfNode===leaf.receiver || plain_send?(leaf.receiver))
      stamp = [host,eigen,key]
      throw :stop,:reader_cycle unless @visiting.add?(stamp)
      begin
        throw :stop,:reader_depth if depth>=12
        events[@current] << :delegate
        @needs.merge(%i[reader_path verified_reader fixed_definitions body_identity])
        value(leaf,[key,host,eigen,depth+1,body])
      ensure
        @visiting.delete(stamp)
      end
    end
  end
end
