# frozen_string_literal: true

require_relative "active_bodies"
require_relative "covered_writers"

module Chain
  module HelperStores
    # For normal completion the last direct assignment returns exactly
    # the object stored. Read it before any further dispatch on this path.
    def preceding(read,body)
      return unless Prism::StatementsNode===body.body
      body.body.body.each_cons(2) do |call,use|
        use = use.value if Prism::InstanceVariableWriteNode===use || Prism::LocalVariableWriteNode===use
        use = use.arguments.arguments.first if Prism::ReturnNode===use && use.arguments&.arguments&.one?
        next unless use.equal?(read) && Prism::CallNode===call
        next if call.receiver && !(Prism::SelfNode===call.receiver)
        next if call.block || call.safe_navigation? || call.attribute_write? || call.arguments
        next if Requirements::REFLECTION.include?(call.name) || %i[initialize method_missing].include?(call.name)
        return call
      end
      nil
    end

    def stored(node,ctx)
      _,host,eigen,_,body = ctx
      return super if eigen || !(Prism::InstanceVariableReadNode===node)
      call = preceding(node,body)
      return super unless call
      events[@current] << :adjacent
      owner,side,info = lookup(host,false,call.name.to_s)
      return super unless side==false && Array===info && info[2]==call.name.to_s
      key = ["::#{owner}",false,info[2]]
      rows = @targets.fetch(method_id(key),[])
      return super unless rows.one?
      _,helper,path = rows.first
      return super unless path==info.first && helper.location.start_line==info[1] && !helper.parameters
      return super unless Prism::StatementsNode===helper.body
      last = helper.body.body.last
      return super unless Prism::InstanceVariableWriteNode===last && last.name==node.name
      parts = ResponseRoute.nodes(helper)
      return super if parts.any? { |n| n!=helper && (ExitSlice::NEST+%i[return_node block_node ensure_node]).include?(n.type) }
      return super if parts.grep(Prism::CallNode).any? { |c| Requirements::REFLECTION.include?(c.name) }
      events[@current] << :helper_store
      @needs.merge(%i[helper_store fixed_definitions])
      return [NormalResults::LITERALS.fetch(last.value.type)] if NormalResults::LITERALS.key?(last.value.type)
      product(method_id(key))
    end

    class Returns < ActiveBodies::Returns
      include HelperStores
      def required_evidence = :helper_store
      def proof(id)
        result = super
        throw :stop,:unused unless @needs.include?(:helper_store)
        result
      end
    end

    class Fields < CoveredWriters
      include HelperStores
      attr_accessor :cohort
      def collect(id)
        throw :stop,:outside unless cohort.include?(id)
        result = super
        throw :stop,:unused unless @needs.include?(:helper_store)
        result
      end
    end
  end
end
