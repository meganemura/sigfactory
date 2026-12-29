# frozen_string_literal: true

require_relative "guarded_dispatch"
require_relative "eager_score"

module Chain
  class ExternalGuardCalls < EagerScore
    # Hypotheses for checks on the actual value, including the cached path.
    def self.proposal(owner,body)
      tag = case owner
            when ["::ActionController::StrongParameters",false,"params"] then "::ActionController::Parameters"
            when ["::ActiveModel::Validations",false,"errors"] then "::ActiveModel::Errors"
            end
      return unless tag && body&.body.is_a?(Prism::StatementsNode)
      write = body.body.body.last
      return unless Prism::InstanceVariableOrWriteNode === write
      node = write.value
      if Prism::BeginNode === node
        return if node.rescue_clause || node.ensure_clause || node.else_clause
        node = node.statements&.body&.last
      end
      return unless Prism::CallNode === node && node.name == :new && !node.safe_navigation?
      tag if node.receiver&.slice == tag.split("::").last
    end

    def self.rest_fit?(params,count)
      return false unless params&.rest && count && !params.keyword_rest && params.keywords.empty?
      positional = params.requireds + params.posts
      positional.all? { |p| Prism::RequiredParameterNode === p } && count >= positional.size
    end

    def screen(slot,name,call)
      owner = JSON.parse(slot.delete_prefix("external:")).first
      _,key,info = FieldLookup.first(@modules,owner)
      return :unmapped unless key == owner
      tag = self.class.proposal(owner,body(owner,info))
      return :no_proposal unless tag
      status = GuardedDispatch.lookup(@modules,Set[tag],name)
      return status unless %i[direct inherited].include?(status)
      result = inspect_call(Set[tag.delete_prefix("::")],call)
      return result unless result == :shape
      _,dest,source = FieldLookup.first(@modules,[tag,false,name])
      params = body(dest,source).parameters
      self.class.rest_fit?(params,CallShapes.arity(call)) ? :rest : :shape
    end

    def self.report(data,runs,scans,readers,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      counts = Hash.new(0)
      FamilyOverlap.report(data,projects) do |needs,uses,_,chosen|
        JointInputFloor.partition(needs,uses).fetch(:initial).each do |input,targets|
          i,_,token = input
          id,index,_ = JSON.parse(token.delete_prefix("review:"))
          request = runs[i][5].fetch(id).fetch(index)
          slot = request.first
          next unless slot&.start_with?("external:")
          call = scans[i].call_sites(request)&.first
          name = request.last.first
          next unless call && name == call.name.to_s && CallShapes.arity(call)
          label = readers[i].screen(slot,name,call)
          family = JSON.parse(slot.delete_prefix("external:")).first
          group = %w[params errors].include?(family.last) ? family.last : :other
          yield needs,input,request,label,chosen if block_given?
          [label,[group,label]].each do |k|
            groups[k].merge(targets)
            counts[k] += 1
          end
        end
        masks = CohortCurve.masks(needs.keys.to_set,projects)
        groups.each { |k,ids| p [k,counts[k],CohortCurve.counts(ids,masks)] }
      end
    end
  end
end
