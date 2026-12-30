# frozen_string_literal: true

require_relative "rest_elements"

module Chain
  class SuperEntries < RestElements
    Forward = Data.define(:name)
    attr_reader :attempts

    def skip_entry?(id) = !cohort.include?(id)

    def prepare_actuals(extra)
      super
      @attempts = Hash.new { |h,k| h[k]=[] }
      @supers = Hash.new { |h,k| h[k]=[] }
      defs.each do |key,bodies|
        bodies.each do |body|
          ResponseRoute.nodes(body).each do |node|
            next unless Prism::SuperNode===node || Prism::ForwardingSuperNode===node
            @supers[key.last] << [key,body,node]
          end
        end
      end
    end

    def expected(key,body)
      line = body.location.start_line
      _,path,start = @locations.find { |limit,*| limit>=line }
      throw :blocked,:position unless path
      [key.first.delete_prefix("::"),key[1],["/runbox/app#{path}",line-start,key.last]]
    end

    def destination(scope,body,key)
      owner = scope.first.delete_prefix("::")
      origin = scope[1] ? "<#{owner}>" : owner
      dest = key[1] ? "<#{key.first.delete_prefix('::')}>" : key.first.delete_prefix("::")
      attempts[key] << :same_name
      chains = @modules.values.flat_map do |info|
        next [] unless info["class"]
        [info["objects"],info["itself"]].compact.filter_map do |seq|
          next unless seq.include?(origin)
          throw :blocked,:duplicate_ancestor if seq.count(origin)>1
          suffix = seq.drop(seq.index(origin)+1)
          suffix if suffix.include?(dest)
        end
      end.uniq
      return false if chains.empty?
      attempts[key] << :ancestor
      throw :blocked,:multiple unless defs[scope].one? && defs[key].one?
      throw :blocked,:caller unless lookup_chain([origin],key.last)==expected(scope,body)
      target = expected(key,defs[key].first)
      chains.map do |suffix|
        found = lookup_chain(suffix,key.last)
        throw :blocked,:late unless found
        throw :blocked,:identity if found.take(2)==target.take(2) && found!=target
        found==target
      end.any?
    end

    def forwarded(body,params)
      src = body.parameters
      throw :blocked,:shape unless src && !params.rest && !params.keyword_rest &&
        !src.rest && !src.keyword_rest && src.posts.empty? && params.posts.empty? &&
        src.optionals.empty? && params.optionals.empty? &&
        (src.requireds+params.requireds).all? { |p| Prism::RequiredParameterNode===p } &&
        (src.keywords+params.keywords).all? { |p| Prism::RequiredKeywordParameterNode===p }
      throw :blocked,:arity unless src.requireds.size==params.requireds.size &&
        src.keywords.map(&:name).sort==params.keywords.map(&:name).sort
      parts = ResponseRoute.nodes(body)
      throw :blocked,:rebound if parts.any? { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) }
      actual = (src.requireds+src.keywords).map(&:name)
      throw :blocked,:duplicate unless actual.size==actual.uniq.size
      (params.requireds.zip(src.requireds)+params.keywords.map { |p| [p,p] }).to_h do |p,arg|
        [p.name,[:actual,Forward.new(arg.name)]]
      end
    end

    def build_packet(key,params)
      packet = super
      @supers[key.last].each do |scope,body,node|
        next unless destination(scope,body,key)
        parts = ResponseRoute.nodes(body)
        throw :blocked,:scope if parts.any? { |n| n!=body && (ExitSlice::NEST+[:block_node]).include?(n.type) }
        throw :blocked,:reflection if parts.grep(Prism::CallNode).any? { |c| Requirements::REFLECTION.include?(c.name) }
        call = Prism.parse("forward()").value.statements.body.first
        if Prism::ForwardingSuperNode===node
          mapping = forwarded(body,params)
          attempts[key] << :implicit
        else
          call = call.copy(arguments:node.arguments)
          mapping = columns(params,call)
          attempts[key] << :explicit
        end
        @contexts[call] = scope
        packet.sites << [:here,call,mapping]
        packet.needs << :super_entry
      end
      packet
    end

    def values_for(id,node,scope,edges,default=false)
      return super unless Forward===node
      [transfer(id,parameter_id(scope,node.name))]
    end

    def collect(id)
      result = super
      throw :blocked,:unused unless @evidence.include?(:super_entry)
      result
    end
  end
end
